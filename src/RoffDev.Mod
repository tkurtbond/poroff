MODULE RoffDev;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* RoffDev: a typesetter's description, read from the text of its DESC
   file and of its font files, as troff and dpost read them.

   Ported from heirloom-doctools' troff/troff.d/makedev.c (readdesc,
   readfont, _readfont, getlig, mopen, sget, iget, cget, peek and the
   skipline macro) and dev.h (struct dev, struct Font), at 2e9b0c6,
   under their licence, the CDDL (LICENSE.d/OPENSOLARIS.LICENSE).
   makedev.c's headers:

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

	Copyright 1989 Sun Microsystems, Inc.  All rights reserved.
	Use is subject to license terms.

	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T
	  All Rights Reserved

	from OpenSolaris "makedev.c	1.6	05/06/08 SMI"

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

	Sccsid @(#)makedev.c	1.16 (gritter) 9/22/06

	University Copyright- Copyright (c) 1982, 1986, 1988
	The Regents of the University of California
	All Rights Reserved

	University Acknowledgment- Portions of this document are derived from
	software developed by the University of California, Berkeley, and its
	contributors.

   The C packs a device into one block of bytes, as makedev once wrote
   it to DESC.out; here it is records and open arrays, which keep what
   the C kept.

   How the files are read: the whole file is read into a buffer with a
   0X after it, and taken a word at a time (Sget: a word ends at white
   space or at a 0X, which ends the file early) or a number at a time
   (Iget, as strtol, which skips white space, newlines included). A
   word that ends at a newline leaves delc a newline, so Skipline, which
   skips the rest of a line, does nothing after it.

   DESC holds commands, each a word and what follows it: numbers (res,
   hor, vert, unitwidth, sizescale, paperwidth, paperlength,
   biggestfont, spare2, encoding), flags (allpunct, anysize, afmfonts,
   lc_ctype), the sizes, ended by 0, the fonts (a count and their
   names), and the charset, every word to the end of the file: the
   names of the special characters. A word beginning with # skips the
   rest of its line. Any other word is reported, "Unknown command",
   and passed over, so white space at the end of the file, before the
   charset, reports an empty command. Then each of the fonts is read
   from the directory DESC is in, with messages.

   A font file holds name, internalname, special, spare1 (which skips a
   byte), ligatures (up to a 0) and spacewidth, and then its charset, to
   the end of the file: a line for each character, its name, width,
   kern (ascender and descender) and code (in C's notation: 0x for hex,
   0 for octal), or its name and " for another name of the character
   before. A name of one byte is an ASCII character; "---" has no name;
   any other must be in the device's charset. Unknown words are passed
   over without a word.

   What the C does, which this keeps:
   - nwfont is the device's biggestfont, if that is as large as the
     font, else the number of characters and 1 for width[0] (and the
     message "font too big" if biggestfont is set).
   - The messages from a font's charset and ligatures end with a
     newline, to which troff adds its own, so they leave a blank line
     (PLAN.md, Phase 5.1, #3a).
   - A number too large for an int is cut to 32 bits as strtol's long
     is on a 64-bit host (RoffStrings.Atoi).
   - A directory named as a font or DESC can't be read, as on Linux,
     where the reference is built, on every system: the C reads its
     bytes where the system gives them (NetBSD).

   What it does differently (docs/user/differences.md):
   - Widths, kerns, codes, nwfont and fitab's entries are kept whole:
     the C keeps each in a char, so a value over 255 wrapped, and a font
     of 255 characters or more overran its tables (PLAN.md, Phase 5.1,
     #1b).
   - Names have no limit: the C kept 9 bytes of a font's name, its
     internal name and the names DESC's fonts command gives (#2b).
   - A font file with no name line, or no charset (unless its name holds
     ".afm"), is reported and not read, and one with no internalname has an empty one, as in GNU
     troff (#4). The C's Font is static and not cleared, so such a font
     kept the name, internal name or nwfont of the font read before it.

   Memory bugs in the C, fixed (PLAN.md, decision 11): the C's tables
   had fixed sizes (60 fonts, 100 sizes, 512 charset names in 2560
   bytes, 256 characters to a font) and overran them; a name of one
   byte outside ASCII indexed fitab below its start; Skipline read the
   byte after the buffer when the file ended in a word with no newline
   after it; and a character line cut short by the file's end took its
   missing values from a line before it. Here the tables grow, a name
   of one byte outside ASCII is passed over, Skipline stops at the end,
   a missing value is 0, and the empty word the C made of white space
   at the end of a font's charset (a character with no name and no
   values, and the message "not in charset") ends the charset. *)

IMPORT RoffDiag, RoffInput, RoffStrings, UnixErrors;

CONST
  (* the ligatures a font has, as members of ligatures *)
  LFF* = 0; LFI* = 1; LFL* = 2; LFFI* = 3; LFFL* = 4;
  (* fitab's entries for the ASCII graphics, " " to 7FX, come before
     those for the charset's names *)
  Ascii* = 128 - 32;
  EOF = -1;
  Newline = 0AX;

TYPE
  String = RoffStrings.String;
  Ints* = POINTER TO ARRAY OF INTEGER;
  Names* = POINTER TO ARRAY OF String;

  Font* = POINTER TO FontDesc;
  FontDesc* = RECORD
    name-, intname-: String;  (* name, internalname *)
    special-: BOOLEAN;
    ligatures-: SET;  (* of LFF .. LFFL *)
    (* the number of table entries a font position takes; the tables
       hold the characters read and width[0], at least 1 entry, and
       entries from LEN(width^) to nwfont-1 are 0 *)
    nwfont-: INTEGER;
    width-, kern-, code-: Ints;  (* by character; width[0] is a space *)
    (* by character code - 32 (ASCII) or Ascii + its index in the
       device's names: the character's index in the tables, or 0 *)
    fitab-: Ints
  END;
  Fonts* = POINTER TO ARRAY OF Font;

  Device* = POINTER TO DeviceDesc;
  DeviceDesc* = RECORD
    res-, hor-, vert-, unitwidth-, sizescale-, paperwidth-,
      paperlength-, biggestfont-, spare2-, encoding-: INTEGER;
    anysize-, allpunct-, afmfonts-, lcCtype-: BOOLEAN;
    nsizes-: INTEGER;
    sizes-: Ints;  (* nsizes of them, then a 0 *)
    nnames-: INTEGER;
    names-: Names;  (* the charset, nnames of them *)
    nfonts-: INTEGER;  (* as DESC says; may be 0 or less *)
    fonts-: Fonts  (* the fonts named, nfonts of them if nfonts > 0 *)
  END;

  (* Reports msg, a message; troff and dpost each put their name before
     it and a newline after *)
  Reporter* = PROCEDURE (msg-: ARRAY OF CHAR);

  File = RECORD
    buf: String;  (* the file's bytes, then a 0X *)
    size, pos: LONGINT;  (* size counts the 0X *)
    delc: INTEGER  (* the byte the last word ended at, or 0 *)
  END;

VAR
  report*: Reporter;
  nl: ARRAY 2 OF CHAR;  (* a newline, as a string *)

PROCEDURE DefaultReport(msg-: ARRAY OF CHAR);
BEGIN
  RoffDiag.Begin; RoffDiag.String(msg); RoffDiag.Ln; RoffDiag.End
END DefaultReport;

(* Reads the file at path into f; FALSE if it can't be opened or read *)
PROCEDURE Open(path-: ARRAY OF CHAR; VAR f: File): BOOLEAN;
  VAR r: RoffInput.Reader; err: UnixErrors.Error; ch: CHAR;
    b: String; i, n: LONGINT;
BEGIN
  IF ~RoffInput.Open(path, r, err) THEN RETURN FALSE END;
  (* The C reads a directory's bytes where the system gives them
     (NetBSD) and fails where it doesn't (Linux): poroff
     fails on every system, as the reference does. *)
  IF RoffInput.IsDirectory(r) THEN RoffInput.Close(r); RETURN FALSE END;
  NEW(f.buf, 4096); n := 0;
  WHILE RoffInput.Read(r, ch) DO
    IF n + 1 >= LEN(f.buf^) THEN
      NEW(b, 2 * LEN(f.buf^));
      FOR i := 0 TO n - 1 DO b[i] := f.buf[i] END;
      f.buf := b
    END;
    f.buf[n] := ch; INC(n)
  END;
  RoffInput.Close(r);
  IF r.failed THEN RETURN FALSE END;
  f.buf[n] := 0X; f.size := n + 1; f.pos := 0; f.delc := 0;
  RETURN TRUE
END Open;

(* The next word, in w: sget. The C ends each word in the buffer with a
   0X, and so does this, so the buffer is no string to take a part of
   (RoffStrings.Sub stops at the first 0X): the word is copied here. *)
PROCEDURE Sget(VAR f: File; VAR w: String): BOOLEAN;
  VAR ch: CHAR; start, i: LONGINT;
BEGIN
  IF f.pos >= f.size - 1 THEN RETURN FALSE END;
  REPEAT ch := f.buf[f.pos]; INC(f.pos) UNTIL ~RoffStrings.IsSpace(ch);
  start := f.pos - 1;
  IF ch # 0X THEN
    REPEAT ch := f.buf[f.pos]; INC(f.pos)
    UNTIL (ch = 0X) OR RoffStrings.IsSpace(ch)
  END;
  f.delc := ORD(ch);
  f.buf[f.pos - 1] := 0X;
  NEW(w, f.pos - start);
  FOR i := start TO f.pos - 1 DO w[i - start] := f.buf[i] END;
  RETURN TRUE
END Sget;

(* The value of the digit ch, or 99 *)
PROCEDURE Digit(ch: CHAR): INTEGER;
BEGIN
  IF (ch >= "0") & (ch <= "9") THEN RETURN ORD(ch) - ORD("0")
  ELSIF (ch >= "a") & (ch <= "z") THEN RETURN ORD(ch) - ORD("a") + 10
  ELSIF (ch >= "A") & (ch <= "Z") THEN RETURN ORD(ch) - ORD("A") + 10
  ELSE RETURN 99
  END
END Digit;

(* The next number, in base (or as C writes it, for 0), in v: iget,
   with strtol as glibc's. EOF, leaving v, at the end of the file; else
   whether there was a number (with none, v is 0 and nothing is read). *)
PROCEDURE Iget(VAR f: File; VAR v: INTEGER; base: INTEGER): INTEGER;
  VAR p, end: LONGINT; m: HUGEINT; d: INTEGER; neg, over, got: BOOLEAN;
BEGIN
  IF f.pos >= f.size - 1 THEN RETURN EOF END;
  p := f.pos;
  WHILE RoffStrings.IsSpace(f.buf[p]) DO INC(p) END;
  neg := FALSE;
  IF (f.buf[p] = "-") OR (f.buf[p] = "+") THEN
    neg := f.buf[p] = "-"; INC(p)
  END;
  end := f.pos;  (* with no digits, strtol ends where it began *)
  IF (base = 0) OR (base = 16) THEN
    IF (f.buf[p] = "0") & ((f.buf[p + 1] = "x") OR (f.buf[p + 1] = "X")) THEN
      (* "0x" and no hex digit is the number 0, ended at the x *)
      end := p + 1; INC(p, 2); base := 16
    ELSIF base = 0 THEN
      IF f.buf[p] = "0" THEN base := 8 ELSE base := 10 END
    END
  END;
  m := 0; over := FALSE; got := FALSE;
  LOOP
    d := Digit(f.buf[p]);
    IF d >= base THEN EXIT END;
    (* m is the magnitude; past MAX(HUGEINT) it is held there, and for
       a negative number MIN(HUGEINT) is what strtol gives anyway *)
    IF ~over THEN
      IF m > (MAX(HUGEINT) - d) DIV base THEN over := TRUE
      ELSE m := m * base + d
      END
    END;
    INC(p); got := TRUE
  END;
  IF got THEN end := p END;
  IF over THEN
    IF neg THEN m := MIN(HUGEINT) ELSE m := MAX(HUGEINT) END
  ELSIF neg THEN m := -m
  END;
  m := m MOD 100000000H;
  IF m >= 80000000H THEN m := m - 100000000H END;
  v := SHORT(m);
  f.pos := end; f.delc := 0;
  (* iget's gotit: the number ended in a digit *)
  IF (end > 0) & (f.buf[end - 1] >= "0") & (f.buf[end - 1] <= "9") THEN
    RETURN 1
  ELSE
    RETURN 0
  END
END Iget;

(* The next byte, or EOF: cget *)
PROCEDURE Cget(VAR f: File): INTEGER;
BEGIN
  IF f.pos >= f.size - 1 THEN RETURN EOF END;
  f.delc := 0; INC(f.pos);
  RETURN ORD(f.buf[f.pos - 1])
END Cget;

(* The next byte that isn't white space, left unread, or EOF: peek *)
PROCEDURE Peek(VAR f: File): INTEGER;
  VAR p: LONGINT;
BEGIN
  IF f.pos >= f.size - 1 THEN RETURN EOF END;
  p := f.pos;
  WHILE RoffStrings.IsSpace(f.buf[p]) DO INC(p) END;
  RETURN ORD(f.buf[p])
END Peek;

(* Skips the rest of the line, unless the last word ended it: skipline,
   which went on to the byte after the buffer if the file ended in a
   word *)
PROCEDURE Skipline(VAR f: File);
  VAR ch: CHAR;
BEGIN
  IF f.delc # ORD(Newline) THEN
    REPEAT
      IF f.pos >= f.size THEN RETURN END;
      ch := f.buf[f.pos]; INC(f.pos)
    UNTIL (ch = Newline) OR (ch = 0X)
  END
END Skipline;

PROCEDURE Report2(a-, b-: ARRAY OF CHAR);
  VAR s: String;
BEGIN
  s := RoffStrings.Concat(a, b); report(s^)
END Report2;

PROCEDURE Report4(a-, b-, c-, d-: ARRAY OF CHAR);
  VAR s, t: String;
BEGIN
  s := RoffStrings.Concat(a, b); t := RoffStrings.Concat3(s^, c, d);
  report(t^)
END Report4;

(* The ligatures, up to a 0: getlig *)
PROCEDURE GetLig(VAR f: File; warn: BOOLEAN): SET;
  VAR lig: SET; w: String;
BEGIN
  lig := {};
  WHILE Sget(f, w) & (w^ # "0") DO
    IF w^ = "fi" THEN INCL(lig, LFI)
    ELSIF w^ = "fl" THEN INCL(lig, LFL)
    ELSIF w^ = "ff" THEN INCL(lig, LFF)
    ELSIF w^ = "ffi" THEN INCL(lig, LFFI)
    ELSIF w^ = "ffl" THEN INCL(lig, LFFL)
    ELSIF warn THEN Report4("illegal ligature ", w^, nl, "")
    END
  END;
  Skipline(f);
  RETURN lig
END GetLig;

(* a with room for at least n entries, its own kept, the rest 0 *)
PROCEDURE Grow(a: Ints; n: LONGINT): Ints;
  VAR b: Ints; i: LONGINT;
BEGIN
  IF n <= LEN(a^) THEN RETURN a END;
  IF n < 2 * LEN(a^) THEN n := 2 * LEN(a^) END;
  NEW(b, n);
  FOR i := 0 TO LEN(a^) - 1 DO b[i] := a[i] END;
  FOR i := LEN(a^) TO n - 1 DO b[i] := 0 END;
  RETURN b
END Grow;

PROCEDURE GrowNames(a: Names; n: LONGINT): Names;
  VAR b: Names; i: LONGINT;
BEGIN
  IF n <= LEN(a^) THEN RETURN a END;
  IF n < 2 * LEN(a^) THEN n := 2 * LEN(a^) END;
  NEW(b, n);
  FOR i := 0 TO LEN(a^) - 1 DO b[i] := a[i] END;
  FOR i := LEN(a^) TO n - 1 DO b[i] := NIL END;
  RETURN b
END GrowNames;

(* a's first n entries, in an array of at least 1 *)
PROCEDURE Trim(a: Ints; n: LONGINT): Ints;
  VAR b: Ints; i: LONGINT;
BEGIN
  IF n < 1 THEN n := 1 END;
  NEW(b, n);
  FOR i := 0 TO n - 1 DO b[i] := a[i] END;
  RETURN b
END Trim;

(* Whether s holds ".afm": a font whose metrics are in an AFM file, as
   ptinit (t10.c) decides by strstr *)
PROCEDURE IsAfm(s-: ARRAY OF CHAR): BOOLEAN;
  VAR i, n: LONGINT;
BEGIN
  n := RoffStrings.Length(s); i := 0;
  WHILE (i + 4 <= n) & ~((s[i] = ".") & (s[i+1] = "a") & (s[i+2] = "f")
      & (s[i+3] = "m")) DO
    INC(i)
  END;
  RETURN i + 4 <= n
END IsAfm;

(* x DIV y as C divides, toward 0 *)
PROCEDURE Quot(x: HUGEINT; y: INTEGER): HUGEINT;
BEGIN
  IF x >= 0 THEN RETURN x DIV y ELSE RETURN -((-x) DIV y) END
END Quot;

(* The font in the file at path, for device d; NIL if the file can't be
   read, or has no name line or no charset, reported if warn: readfont,
   _readfont *)
PROCEDURE ReadFont*(path-: ARRAY OF CHAR; d: Device; warn: BOOLEAN): Font;
  VAR f: File; ft: Font; w, ch: String; width, kern, code: Ints;
    nw, n, v, spacewidth, i: INTEGER; s: HUGEINT; msg: String;
    charset: BOOLEAN;
BEGIN
  IF ~Open(path, f) THEN
    IF warn THEN Report2("Can't load font ", path) END;
    RETURN NIL
  END;
  NEW(ft);
  ft.name := NIL; ft.intname := RoffStrings.New(""); ft.nwfont := 0;
  charset := FALSE;
  ft.special := FALSE; ft.ligatures := {};
  NEW(ft.fitab, Ascii + d.nnames);
  FOR i := 0 TO Ascii + d.nnames - 1 DO ft.fitab[i] := 0 END;
  NEW(width, 256); NEW(kern, 256); NEW(code, 256);
  FOR i := 0 TO 255 DO width[i] := 0; kern[i] := 0; code[i] := 0 END;
  spacewidth := 0; nw := 0;
  WHILE Sget(f, w) DO
    IF w[0] = "#" THEN Skipline(f)
    ELSIF w^ = "name" THEN
      IF Sget(f, ch) THEN ft.name := ch END
    ELSIF w^ = "internalname" THEN
      IF Sget(f, ch) THEN ft.intname := ch END
    ELSIF w^ = "special" THEN ft.special := TRUE
    ELSIF w^ = "spare1" THEN v := Cget(f)
    ELSIF w^ = "ligatures" THEN ft.ligatures := GetLig(f, warn)
    ELSIF w^ = "spacewidth" THEN
      v := Iget(f, spacewidth, 10);
      width[0] := spacewidth
    ELSIF w^ = "charset" THEN
      charset := TRUE;
      Skipline(f);
      nw := 0;
      (* widths are origin 1, so that a fitab of 0 means "not there" *)
      WHILE Sget(f, ch) & ((ch[0] # 0X) OR (f.pos < f.size)) DO
        IF Peek(f) # ORD('"') THEN  (* not a name of the one before *)
          INC(nw);
          width := Grow(width, nw + 1); kern := Grow(kern, nw + 1);
          code := Grow(code, nw + 1);
          v := 0; i := Iget(f, v, 10); width[nw] := v;
          v := 0; i := Iget(f, v, 10); kern[nw] := v;
          v := 0; i := Iget(f, v, 0); code[nw] := v
        END;
        IF RoffStrings.Length(ch^) = 1 THEN
          IF (ch[0] >= " ") & (ORD(ch[0]) < 128) THEN
            ft.fitab[ORD(ch[0]) - 32] := nw
          END
        ELSIF ch^ # "---" THEN
          i := 0;
          WHILE (i < d.nnames) & ~RoffStrings.Equal(d.names[i]^, ch^) DO
            INC(i)
          END;
          IF i < d.nnames THEN ft.fitab[Ascii + i] := nw
          ELSIF warn THEN
            msg := RoffStrings.Concat3("font ", path, ": ");
            Report4(msg^, ch^, " not in charset", nl)
          END
        END;
        Skipline(f)
      END;
      INC(nw);
      IF d.biggestfont >= nw THEN n := d.biggestfont
      ELSE
        IF (d.biggestfont > 0) & warn THEN
          Report4("font ", path, " too big", nl)
        END;
        n := nw
      END;
      ft.nwfont := n
    END
  END;
  IF spacewidth = 0 THEN
    s := (LONG(d.res) * d.unitwidth) MOD 100000000H;
    IF s >= 80000000H THEN s := s - 100000000H END;
    width[0] := SHORT(Quot(Quot(s, 72), 3))
  END;
  ft.width := Trim(width, nw); ft.kern := Trim(kern, nw);
  ft.code := Trim(code, nw);
  (* #4: as GNU troff, which says "font description 'name' directive
     missing", and the same of the charset; an AFM font's charset is
     in its AFM file (devps's are no more than "name R.afm") *)
  IF ft.name = NIL THEN
    IF warn THEN Report4("font ", path, ": name missing", "") END;
    RETURN NIL
  ELSIF ~charset & ~IsAfm(ft.name^) THEN
    IF warn THEN Report4("font ", path, ": charset missing", "") END;
    RETURN NIL
  END;
  RETURN ft
END ReadFont;

(* A device with no DESC file and no fonts, of resolution res and
   unitwidth, hor and vert 1, whose fonts are AFM, OpenType or TrueType
   fonts: otfdump.c's devinit, for otf_info *)
PROCEDURE Plain*(res, unitwidth: INTEGER): Device;
  VAR d: Device;
BEGIN
  NEW(d);
  d.res := res; d.hor := 1; d.vert := 1; d.unitwidth := unitwidth;
  d.sizescale := 0; d.paperwidth := 0; d.paperlength := 0;
  d.biggestfont := 0; d.spare2 := 0; d.encoding := 0;
  d.anysize := FALSE; d.allpunct := FALSE; d.afmfonts := TRUE;
  d.lcCtype := FALSE; d.nsizes := 0; d.nnames := 0; d.nfonts := 0;
  NEW(d.sizes, 1); d.sizes[0] := 0; NEW(d.names, 1); d.names[0] := NIL;
  RETURN d
END Plain;

(* The device that the DESC file at path describes, with its fonts; NIL
   if it, or one of its fonts, can't be read, which is reported:
   readdesc *)
PROCEDURE ReadDesc*(path-: ARRAY OF CHAR): Device;
  VAR f: File; d: Device; w, dir, p: String; fname: Names;
    sizes: Ints; v, i, r, nnames: INTEGER; slash, j: LONGINT;
BEGIN
  IF ~Open(path, f) THEN
    Report2("can't open tables for ", path); RETURN NIL
  END;
  NEW(d);
  d.res := 0; d.hor := 0; d.vert := 0; d.unitwidth := 0;
  d.sizescale := 0; d.paperwidth := 0; d.paperlength := 0;
  d.biggestfont := 0; d.spare2 := 0; d.encoding := 0;
  d.anysize := FALSE; d.allpunct := FALSE; d.afmfonts := FALSE;
  d.lcCtype := FALSE; d.nsizes := 0; d.nnames := 0; d.nfonts := 0;
  NEW(sizes, 16); NEW(d.names, 1); d.names[0] := NIL;
  NEW(fname, 16);
  FOR i := 0 TO 15 DO fname[i] := RoffStrings.New("") END;
  WHILE Sget(f, w) DO
    IF w[0] = "#" THEN Skipline(f)
    ELSIF w^ = "res" THEN r := Iget(f, d.res, 10)
    ELSIF w^ = "hor" THEN r := Iget(f, d.hor, 10)
    ELSIF w^ = "vert" THEN r := Iget(f, d.vert, 10)
    ELSIF w^ = "unitwidth" THEN r := Iget(f, d.unitwidth, 10)
    ELSIF w^ = "sizescale" THEN r := Iget(f, d.sizescale, 10)
    ELSIF w^ = "paperwidth" THEN r := Iget(f, d.paperwidth, 10)
    ELSIF w^ = "paperlength" THEN r := Iget(f, d.paperlength, 10)
    ELSIF w^ = "biggestfont" THEN r := Iget(f, d.biggestfont, 10)
    ELSIF w^ = "spare2" THEN r := Iget(f, d.spare2, 10)
    ELSIF w^ = "encoding" THEN r := Iget(f, d.encoding, 10)
    ELSIF w^ = "allpunct" THEN d.allpunct := TRUE
    ELSIF w^ = "anysize" THEN d.anysize := TRUE
    ELSIF w^ = "afmfonts" THEN d.afmfonts := TRUE
    ELSIF w^ = "lc_ctype" THEN d.lcCtype := TRUE
    ELSIF w^ = "sizes" THEN
      d.nsizes := 0;
      WHILE (Iget(f, v, 10) # EOF) & (v # 0) DO
        sizes := Grow(sizes, d.nsizes + 2);
        sizes[d.nsizes] := v; INC(d.nsizes)
      END
    ELSIF w^ = "fonts" THEN
      r := Iget(f, d.nfonts, 10);
      (* past the file's end Sget finds nothing more, so the names
         stop there; those not given keep what they were, "" at first *)
      i := 0;
      WHILE (i < d.nfonts) & Sget(f, p) DO
        IF i >= LEN(fname^) THEN
          fname := GrowNames(fname, i + 1);
          FOR j := i TO LEN(fname^) - 1 DO
            fname[j] := RoffStrings.New("")
          END
        END;
        fname[i] := p; INC(i)
      END
    ELSIF w^ = "charset" THEN
      nnames := 0;
      WHILE Sget(f, p) DO
        d.names := GrowNames(d.names, nnames + 1);
        d.names[nnames] := p; INC(nnames)
      END;
      d.nnames := nnames
    ELSE
      Report4("Unknown command ", w^, " in ", path)
    END
  END;
  d.sizes := Trim(sizes, d.nsizes + 1);
  d.sizes[d.nsizes] := 0;
  (* the fonts are in DESC's directory *)
  slash := -1;
  FOR j := 0 TO RoffStrings.Length(path) - 1 DO
    IF path[j] = "/" THEN slash := j END
  END;
  dir := RoffStrings.Sub(path, 0, slash + 1);
  IF d.nfonts > 0 THEN NEW(d.fonts, d.nfonts) ELSE NEW(d.fonts, 1) END;
  FOR i := 0 TO d.nfonts - 1 DO
    IF i < LEN(fname^) THEN p := RoffStrings.Concat(dir^, fname[i]^)
    ELSE p := dir
    END;
    d.fonts[i] := ReadFont(p^, d, TRUE);
    IF d.fonts[i] = NIL THEN RETURN NIL END
  END;
  RETURN d
END ReadDesc;

BEGIN
  report := DefaultReport;
  nl[0] := 0AX; nl[1] := 0X
END RoffDev.
