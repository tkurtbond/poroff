MODULE DpostFont;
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

(* DpostFont: dpost's font positions, and the loading of fonts into
   them. From heirloom-doctools' troff/troff.d/dpost.d/dpost.c: loadfont,
   loadspecial, loaddefault, mapfont, getdevmap, mapdevfont and t_fp,
   with the fontname[], fontbase[], fitab[], fontab[], codetab[] and
   afmfonts[] tables; and misc.c's sget; CDDL, as they are. RoffAfm
   reads the AFM fonts, as dpost does.

   dpost sets fontdir, devname, dev and fontmap as it learns them, and
   the two hooks: fatal, for a fatal error, which returns with -I, and
   mounted, called when a font is put in a position, as t_fp tells the
   rest of dpost that its font has changed.

   A font is read from its AFM file, if there is one (a font of devps,
   or one troff names by its path), else from its font file. An AFM
   file is read once for each map (spec) it is read with, and the
   positions it is put in share it. A path in x font may name an
   OpenType, TrueType or CFF font too, read through RoffOtf, as the
   C's otfget reads it for dpost (with no kerning, ligatures or
   substitutions).

   Memory bugs in the C, fixed (PLAN.md, decision 11):
   - A position beyond NFont, with -I, is passed over, where the C
     writes past fontbase[].
   - A font file that can't be read, with -I, leaves the position as it
     was, where the C reads through a null pointer.
   - A font is loaded only once the device is known (x init), where the
     C reads it for a device of zeros.
   - mapfont's name of no characters is mapped to R, where the C reads
     the byte after its end.
   - "can't open font table" names the path tried, where for a path in
     x font the C names what temp[] was left holding, the last font
     file it made a path for.
   - A font file with no charset (devps's R is "name R.afm" alone,
     read when R.afm can't be found) is loaded with no characters,
     where the C's makefont reads its space width from an empty
     table. *)

IMPORT UnixErrors, UnixFiles, RoffAfm, RoffDev, RoffFontMap, RoffInput,
  S := RoffStrings,
  RoffOtf;  (* not called: it makes itself RoffAfm's OpenType reader *)

CONST
  NFont* = 300;  (* the last position *)
  MapSize = 3;  (* devfontmap's name[] and use[] *)

TYPE
  (* An AFM font read: struct afmtab, with the parts of its struct Font
     that dpost uses *)
  Afm* = POINTER TO AfmDesc;
  AfmDesc* = RECORD
    font-: RoffAfm.Font;
    intname-: S.String;  (* its internal number, after DESC's fonts *)
    special-: BOOLEAN;  (* specfont: its name is S, S<digit> or S?.. *)
    (* by code - 128, the code's place in the encoding vectors written
       for it, subfont * 256 + byte; NIL until they are written *)
    encmap*: RoffDev.Ints;
    next: Afm
  END;

  (* A position's font: fontname[], with fontbase[] and its tables *)
  Mount* = RECORD
    font*: RoffDev.Font;  (* fontbase[] of a font file; NIL if none *)
    afm*: Afm;  (* the AFM font, or NIL *)
    (* the font's tables, from font or afm: fitab[], codetab[], fontab[];
       NIL if none *)
    fitab*, code*, width*: RoffDev.Ints;
    name*: S.String;  (* the font's name, or NIL *)
    number*: INTEGER;  (* its internal number *)
    height*: REAL;  (* from x Height, or 0 *)
    slant*: INTEGER  (* from x Slant *)
  END;

  (* the device map: devfontmap *)
  Pair = POINTER TO PairDesc;
  PairDesc = RECORD
    name, use: S.String;
    next: Pair
  END;

  Reporter* = PROCEDURE (msg-: ARRAY OF CHAR);
  Notifier* = PROCEDURE (n: INTEGER);

VAR
  mounts*: ARRAY NFont + 1 OF Mount;
  nfonts*: INTEGER;  (* the last position used *)
  smnt*: INTEGER;  (* the first special font's position, or 0 *)
  gotspecial*, gotregular*: BOOLEAN;

  fontdir*, devname*: S.String;
  dev*: RoffDev.Device;
  fontmap*: RoffFontMap.Map;
  fatal*: Reporter;
  mounted*: Notifier;

  devmap, devmapLast: Pair;
  devmapRead: BOOLEAN;
  afms, lastafm: Afm;  (* afmfonts[], in the order read *)
  afmcount: INTEGER;

PROCEDURE Int(n: INTEGER): S.String;
  VAR d: ARRAY 12 OF CHAR; s: ARRAY 13 OF CHAR; k, i: INTEGER; m: HUGEINT;
BEGIN
  m := n; i := 0;
  IF m < 0 THEN s[0] := "-"; i := 1; m := -m END;
  k := 0;
  REPEAT d[k] := CHR(ORD("0") + SHORT(SHORT(m MOD 10))); m := m DIV 10; INC(k)
  UNTIL m = 0;
  WHILE k > 0 DO DEC(k); s[i] := d[k]; INC(i) END;
  s[i] := 0X;
  RETURN S.New(s)
END Int;

(* Whether s holds ch *)
PROCEDURE Has(s-: ARRAY OF CHAR; ch: CHAR): BOOLEAN;
  VAR i: LONGINT;
BEGIN
  i := 0;
  WHILE (s[i] # 0X) & (s[i] # ch) DO INC(i) END;
  RETURN s[i] # 0X
END Has;

(* Whether s holds t: strstr *)
PROCEDURE Contains(s-, t-: ARRAY OF CHAR): BOOLEAN;
  VAR i, j: LONGINT;
BEGIN
  i := 0;
  REPEAT
    j := 0;
    WHILE (t[j] # 0X) & (s[i + j] = t[j]) DO INC(j) END;
    IF t[j] = 0X THEN RETURN TRUE END;
    INC(i)
  UNTIL s[i - 1] = 0X;
  RETURN FALSE
END Contains;

(* Whether the file at path can be read: access(path, R_OK) *)
PROCEDURE Readable*(path-: ARRAY OF CHAR): BOOLEAN;
  VAR fd: LONGINT; err: UnixErrors.Error;
BEGIN
  IF UnixFiles.OpenRead(path, {}, fd, err) THEN
    UnixFiles.Close(fd); RETURN TRUE
  END;
  RETURN FALSE
END Readable;

(* The directory of the device's fonts *)
PROCEDURE Dir(): S.String;
BEGIN
  RETURN S.Concat3(fontdir^, "/dev", devname^)
END Dir;

(* Position n has font name, with internal number intname: t_fp *)
PROCEDURE Fp(n: INTEGER; name: S.String; intname-: ARRAY OF CHAR);
BEGIN
  mounts[n].name := name;
  mounts[n].number := S.Atoi(intname, 0);
  mounted(n);
  IF n > nfonts THEN
    nfonts := n; gotspecial := FALSE; gotregular := FALSE
  END
END Fp;

(* The font to use for name, when its file isn't there: mapfont. The
   device's FONTMAP first, then a table of the APS-5's fonts, then by its
   second letter. *)
PROCEDURE MapFont*(name: S.String): S.String;
  VAR m: S.String; ch: CHAR;
BEGIN
  IF fontmap # NIL THEN
    m := RoffFontMap.Get(fontmap, name^);
    IF m # NIL THEN name := m END
  END;
  IF name^ = "G" THEN RETURN S.New("H")
  ELSIF name^ = "LO" THEN RETURN S.New("S")
  ELSIF name^ = "S2" THEN RETURN S.New("S")
  ELSIF name^ = "GI" THEN RETURN S.New("HI")
  ELSIF name^ = "HM" THEN RETURN S.New("H")
  ELSIF name^ = "HK" THEN RETURN S.New("H")
  ELSIF name^ = "HL" THEN RETURN S.New("H")
  ELSIF name^ = "PA" THEN RETURN S.New("R")
  ELSIF name^ = "PI" THEN RETURN S.New("I")
  ELSIF name^ = "PB" THEN RETURN S.New("B")
  ELSIF name^ = "PX" THEN RETURN S.New("BI")
  END;
  IF name[0] = 0X THEN ch := 0X ELSE ch := name[1] END;
  CASE ch OF
  | "I": RETURN S.New("I")
  | "B": RETURN S.New("B")
  | "X": RETURN S.New("BI")
  ELSE RETURN S.New("R")
  END
END MapFont;

(* The file at path's bytes, with a 0X after them, n of them; FALSE if
   it can't be read *)
PROCEDURE Slurp*(path-: ARRAY OF CHAR; VAR buf: S.String; VAR n: LONGINT): BOOLEAN;
  VAR r: RoffInput.Reader; err: UnixErrors.Error; ch: CHAR; a: S.String;
    i: LONGINT;
BEGIN
  IF ~RoffInput.Open(path, r, err) THEN RETURN FALSE END;
  NEW(buf, 256); n := 0;
  WHILE RoffInput.Read(r, ch) DO
    IF n + 1 >= LEN(buf^) THEN
      a := buf; NEW(buf, 2 * LEN(a^));
      FOR i := 0 TO n - 1 DO buf[i] := a[i] END
    END;
    buf[n] := ch; INC(n)
  END;
  buf[n] := 0X;
  RoffInput.Close(r);
  RETURN TRUE
END Slurp;

(* Whether name, the last part of a font's path, is that of a special
   font: S, S and a digit, or S and any byte before a "." *)
PROCEDURE SpecialName(s-: ARRAY OF CHAR): BOOLEAN;
  VAR i, p: LONGINT;
BEGIN
  i := 0; p := 0;
  WHILE s[i] # 0X DO
    IF s[i] = "/" THEN p := i + 1 END;
    INC(i)
  END;
  RETURN (s[p] = "S")
    & ((s[p + 1] = 0X) OR (s[p + 1] >= "0") & (s[p + 1] <= "9") & (s[p + 2] = 0X)
      OR (s[p + 2] = "."))
END SpecialName;

(* The AFM font at path, given as s, read with map spec: the first one
   read already, if any, else read now; NIL if it can't be read.
   intname is the next after DESC's fonts and the AFM fonts read. The
   first, since there can be two: reading may change a font's spec (S
   read as a special font with 0 gets 1028), so that it matches one
   read before, as afmfonts[] does in dpost. *)
PROCEDURE GetAfm(path, s: S.String; spec: INTEGER; forcespecial: BOOLEAN): Afm;
  VAR e: Afm; a: RoffAfm.Font; buf: S.String; size: LONGINT;
BEGIN
  e := afms;
  WHILE (e # NIL) & ~(S.Equal(e.font.path^, path^) & (e.font.spec = spec)) DO
    e := e.next
  END;
  IF e = NIL THEN
    a := RoffAfm.New(path^, s^, spec, dev, NIL);
    IF Slurp(path^, buf, size) & RoffAfm.Get(a, buf^, size) THEN
      NEW(e); e.font := a; INC(afmcount);
      e.intname := Int(dev.nfonts + afmcount);
      e.special := forcespecial; e.encmap := NIL;
      e.next := NIL;
      IF afms = NIL THEN afms := e ELSE lastafm.next := e END;
      lastafm := e
    END
  END;
  RETURN e
END GetAfm;

(* Puts the font s in position n, unless it's there already. From an
   AFM file, if it can be opened: the path s1 or s names, the file s1
   or s ending in .afm, or else s.afm, in the device's directory; spec
   is its map, or else a number in s1, if s names the file. Else, for
   a font named without a "/", from the file s in the device's
   directory, if s1 is empty, else in directory s1; or, if that can't
   be read, from the file mapfont gives. A special font, or one forced
   to be, or an AFM font named S, S and a digit or S?., is the first
   special font, if there is none yet. loadfont *)
PROCEDURE Load*(n: INTEGER; s, s1: S.String; forcespecial: BOOLEAN;
    spec: INTEGER);
  VAR path, msg: S.String; f: RoffDev.Font; e: Afm; special: BOOLEAN;
BEGIN
  IF (n < 0) OR (n > NFont) THEN
    msg := Int(n); msg := S.Concat3("illegal fp command ", msg^, " ");
    msg := S.Concat(msg^, s^);
    fatal(msg^);
    RETURN  (* with -I: decision 11 *)
  END;
  IF dev = NIL THEN RETURN END;  (* before x init: decision 11 *)
  (* an AFM font's namefont is empty in dpost, so it is always mounted
     again *)
  IF (mounts[n].font # NIL) & S.Equal(s^, mounts[n].font.name^) THEN RETURN END;
  IF (s1 # NIL) & Has(s1^, "/") THEN path := RoffAfm.DecodePath(s1^)
  ELSIF (s1 # NIL) & Contains(s1^, ".afm") THEN
    path := Dir(); path := S.Concat3(path^, "/", s1^)
  ELSIF Has(s^, "/") OR Contains(s^, ".afm") THEN
    IF Has(s^, "/") THEN path := RoffAfm.DecodePath(s^)
    ELSE path := Dir(); path := S.Concat3(path^, "/", s^)
    END;
    IF (spec = 0) & (s1 # NIL) THEN spec := S.Atoi(s1^, 0) END
  ELSE
    path := Dir(); path := S.Concat3(path^, "/", s^); path := S.Concat(path^, ".afm")
  END;
  IF Readable(path^) THEN
    IF SpecialName(s^) THEN forcespecial := TRUE END;
    e := GetAfm(path, s, spec, forcespecial);
    IF e = NIL THEN
      msg := S.Concat("can't open font table ", path^); fatal(msg^);
      RETURN  (* with -I: decision 11 *)
    END;
    mounts[n].font := NIL; mounts[n].afm := e;
    mounts[n].fitab := e.font.fitab; mounts[n].code := e.font.code;
    mounts[n].width := e.font.width;
    Fp(n, e.font.fontname, e.intname^);
    special := e.special
  ELSIF Has(s^, "/") THEN
    msg := S.Concat("can't open font table ", path^); fatal(msg^);
    RETURN  (* with -I: decision 11 *)
  ELSE
    IF (s1 = NIL) OR (s1[0] = 0X) THEN path := Dir(); path := S.Concat3(path^, "/", s^)
    ELSE path := S.Concat3(s1^, "/", s^)
    END;
    IF ~Readable(path^) THEN
      path := Dir(); msg := MapFont(s); path := S.Concat3(path^, "/", msg^)
    END;
    f := RoffDev.ReadFont(path^, dev, FALSE);
    IF f = NIL THEN
      msg := S.Concat("can't open font table ", path^); fatal(msg^);
      RETURN  (* with -I: decision 11 *)
    END;
    mounts[n].font := f; mounts[n].afm := NIL;
    mounts[n].fitab := f.fitab; mounts[n].code := f.code; mounts[n].width := f.width;
    Fp(n, f.name, f.intname^);
    special := f.special
  END;
  IF special OR forcespecial THEN
    IF smnt = 0 THEN smnt := n END;
    gotregular := TRUE
  END
END Load;

(* Loads DESC's first font, and its special fonts, after the last
   position used, if they haven't been: loadspecial *)
PROCEDURE LoadSpecial*;
  VAR i: INTEGER;
BEGIN
  IF (dev # NIL) & (dev.nfonts > 0) THEN
    IF ~gotregular THEN
      INC(nfonts); Load(nfonts, dev.fonts[0].name, NIL, FALSE, 0)
    END;
    IF ~gotspecial THEN
      FOR i := 0 TO dev.nfonts - 1 DO
        IF dev.fonts[i].special THEN
          INC(nfonts); Load(nfonts, dev.fonts[i].name, NIL, TRUE, 0)
        END
      END
    END
  END;
  gotregular := TRUE; gotspecial := TRUE
END LoadSpecial;

(* Loads the usual fonts after the last position used, when a position
   with none is asked for: loaddefault *)
PROCEDURE LoadDefault*;
  PROCEDURE One(name: ARRAY OF CHAR);
  BEGIN
    INC(nfonts); Load(nfonts, S.New(name), NIL, name[0] = "S", 0)
  END One;
BEGIN
  One("R"); One("I"); One("B"); One("BI"); One("CW"); One("H"); One("HB");
  One("HX"); One("S1"); One("S")
END LoadDefault;

(* The device map *)

(* The next word of buf from i, within the line, at most size - 1
   bytes of it; FALSE if the line has none. misc.c's sget, which reads
   across lines and gives FALSE for a word of one byte too, so that a
   device map stopped at a name of one letter (PLAN.md, Phase 6.2,
   chunk 2, #1b) *)
PROCEDURE Word(buf-: ARRAY OF CHAR; n: LONGINT; VAR i: LONGINT;
    size: INTEGER; VAR word: S.String): BOOLEAN;
  VAR start, len: LONGINT;
BEGIN
  WHILE (i < n) & (buf[i] # 0AX) & S.IsSpace(buf[i]) DO INC(i) END;
  start := i;
  WHILE (i < n) & ~S.IsSpace(buf[i]) DO INC(i) END;
  len := i - start;
  IF len > size - 1 THEN len := size - 1 END;
  word := S.Sub(buf, start, len);
  RETURN len > 0
END Word;

(* The first word of the file at path, if it can be read and has one:
   documentfonts' reading of a .name file. The C's sget takes no word
   of one byte (#1b) *)
PROCEDURE FirstWord*(path-: ARRAY OF CHAR; VAR word: S.String): BOOLEAN;
  CONST Size = 4096;  (* temp[]'s *)
  VAR buf: S.String; n, i: LONGINT;
BEGIN
  IF ~Slurp(path, buf, n) THEN RETURN FALSE END;
  i := 0;
  WHILE (i < n) & S.IsSpace(buf[i]) DO INC(i) END;
  RETURN Word(buf^, n, i, Size, word)
END FirstWord;

(* The device map, in fontdir/dev<realdev>/fontmaps/<devname>, if it
   hasn't been read and the file is there: pairs of names of one or two
   letters, the font troff asks for and the font to use, one to a line;
   a line whose first word begins with "#" is a comment, and a line
   without two such names is passed over. The C reads words with sget,
   across lines, and stops at a word of one letter, "R" or a lone "#";
   poroff reads each line for itself (PLAN.md, Phase 6.2, chunk 2,
   #1b). getdevmap *)
PROCEDURE ReadDevMap*(realdev: S.String);
  CONST Size = 4096;  (* temp[]'s *)
  VAR path, a, b, buf: S.String; n, i: LONGINT; p: Pair;
BEGIN
  path := S.Concat3(fontdir^, "/dev", realdev^);
  path := S.Concat3(path^, "/fontmaps/", devname^);
  IF ~devmapRead & Slurp(path^, buf, n) THEN
    devmapRead := TRUE;
    i := 0;
    WHILE i < n DO
      IF Word(buf^, n, i, Size, a) & (a[0] # "#") & (S.Length(a^) < MapSize)
          & Word(buf^, n, i, Size, b) & (S.Length(b^) < MapSize) THEN
        NEW(p); p.name := a; p.use := b; p.next := NIL;
        IF devmap = NIL THEN devmap := p ELSE devmapLast.next := p END;
        devmapLast := p
      END;
      WHILE (i < n) & (buf[i] # 0AX) DO INC(i) END;
      IF i < n THEN INC(i) END
    END
  END
END ReadDevMap;

(* The font to load for name, by the device map: mapdevfont *)
PROCEDURE MapDevFont*(name: S.String): S.String;
  VAR p: Pair;
BEGIN
  p := devmap;
  WHILE (p # NIL) & ~S.Equal(p.name^, name^) DO p := p.next END;
  IF p # NIL THEN RETURN p.use END;
  RETURN name
END MapDevFont;

(* Every position empty, as fontinit leaves them *)
PROCEDURE Clear*;
  VAR i: INTEGER;
BEGIN
  FOR i := 0 TO NFont DO
    mounts[i].font := NIL; mounts[i].afm := NIL; mounts[i].fitab := NIL;
    mounts[i].code := NIL; mounts[i].width := NIL;
    mounts[i].name := NIL; mounts[i].number := 0;
    mounts[i].height := 0; mounts[i].slant := 0
  END;
  nfonts := 0; smnt := 0; gotspecial := FALSE; gotregular := FALSE
END Clear;

PROCEDURE NoNotice(n: INTEGER);
END NoNotice;

BEGIN
  Clear;
  fontdir := S.New(""); devname := S.New(""); dev := NIL; fontmap := NIL;
  fatal := NIL; mounted := NoNotice;
  devmap := NIL; devmapLast := NIL; devmapRead := FALSE;
  afms := NIL; lastafm := NIL; afmcount := 0
END DpostFont.
