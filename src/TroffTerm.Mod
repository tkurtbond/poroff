MODULE TroffTerm;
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
 * Copyright 2003 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "n10.c	1.15	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)n10.c	1.33 (gritter) 12/25/06
 *
 * Portions Copyright (c) 2014 Carsten Kunze <carsten.kunze@arcor.de>
 *)
(*
 * University Copyright- Copyright (c) 1982, 1986, 1988
 * The Regents of the University of California
 * All Rights Reserved
 *
 * University Acknowledgment- Portions of this document are derived from
 * software developed by the University of California, Berkeley, and its
 * contributors.
 *)

(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* TroffTerm: nroff's terminal tables, data/nterm/tab.NAME,
   which say how to drive a terminal or printer: its motions, the
   strings that start and end bold and italic, and for each character
   name the string that prints it and its width in characters. From
   heirloom-doctools' troff/nroff.d/n10.c (ptinit's reading of the
   table, skipstr, getstr, getint, findch, addch), CDDL, as this module
   is; the C keeps the names in its AVL tree (stuff/bst/bst.c), and
   this keeps them in a hash table, as only lookup is wanted. What
   ptinit then sets in the formatter (the tabs, page length, line
   length, the special characters of specnames) and in the output
   (utf8oc, csi_width) is done by nroff's modules, not here.

   A table is read twice, as the C reads it:
   - First, a line at a time, for a line that is exactly "charset". If
     the file ends (or holds a NUL) before one, the table is refused,
     "Unexpected end of PATH".
   - Then by words. The header is 25 pairs of a keyword and a value, in
     a fixed order; the keywords are skipped, not checked, so a pair
     left out shifts every value after it. The first 9 values are
     numbers (getint: octal if they begin with 0), the other 16 strings
     (getstr). The next word must be "charset", or the table is
     refused, "device table apparently curdled".
   - The rest is the character set, an entry a line: a name (ended by a
     blank or tab only, so a name may run over a newline), a width of
     one character (its code less "0"'s), and a string. "# " at the
     start of an entry is a comment to the line's end; so is "#" after
     a blank on an entry's line, and at the start of an entry that
     follows an entry ending its line, since the C notes a new line only
     when it skips a newline between entries, not the one it steps over
     after an entry's string. Entry i is character 256 + i; the codes
     below 256 are one character wide. A name given twice keeps its
     first entry (findch finds that), with bst's complaint, but still
     takes a character. More than 768 entries (NCHARS, 1024 when the
     table is read, less 256) refuse the table, "too many names in
     charset for PATH".

   A string (getstr) is a word, or what is between double quotes, with
   escapes: \ddd three octal digits, \xHH two hex digits, \d one digit
   (its value), \b \n \r \t, and \c for any other c. The C keeps it as
   a C string, so a NUL in it (from the file or an escape) ends it
   there; so does this.

   The table's NAME is nroff's -T: "locale" reads tab.utf8 under a
   UTF-8 locale and tab.lp under any other, and "lp", or "locale" read
   as lp, marks the table as lp's (the C's tlp), which the output
   treats apart. "ansi" (poroff's own, PLAN.md, Phase 17.4) reads
   tab.ansi and marks it as UTF-8, as "locale" is under a UTF-8
   locale, and as a table of ANSI SGR codes, whose bold and italic the
   output turns off at each line's end.

   Differences from the C (decision 11): the C reads past the end of
   its copy of the file where the table ends early: skipstr, getstr and
   the scan of a name look for a blank, not for the end, and an entry's
   width and string are read wherever the name ended. Here a read past
   the end gives 0X and those scans stop at the end, so a table that
   ends early ends with empty strings and zeros: one whose header stops
   short is curdled. And a file that can't be read (a directory on
   Linux) is read as empty, where the C reads its uninitialised
   buffer. A width is the byte less "0" taken as a signed char, as the
   C's char is on x86 (on arm64 it is unsigned, so a width byte past
   127 gives another width there). *)

IMPORT RoffInput, RoffDiag, RoffStrings, UnixErrors;

CONST
  SpecStart* = 256;  (* _SPECCHAR_ST: the first character of the set *)
  NChars* = 1024;  (* NCHARS when the table is read: morechars(1)'s *)
  Buckets = 256;

TYPE
  String = RoffStrings.String;
  Name = POINTER TO NameDesc;
  NameDesc = RECORD
    next: Name;
    name: String;
    index: INTEGER  (* its entry: character SpecStart + index *)
  END;
  Table* = POINTER TO TableDesc;
  TableDesc* = RECORD
    (* tw.h's struct t, in its order *)
    bset-, breset-: INTEGER;  (* terminal modes to set and reset *)
    hor-, vert-, newline-, char-, em-, halfline-, adj-: INTEGER;
    twinit-, twrest-, twnl-, hlr-, hlf-, flr-, bdon-, bdoff-,
    iton-, itoff-, ploton-, plotoff-, up-, down-, right-, left-: String;
    (* codetab[i], the string of character SpecStart + i, for i below
       count; NIL above *)
    codetab-: POINTER TO ARRAY OF String;
    (* width[c], character c's width in characters: 1 below SpecStart,
       an entry's width from SpecStart, 0 past the entries *)
    width-: POINTER TO ARRAY OF INTEGER;
    (* names[i], entry i's name as the file gives it, a duplicate's
       too; the C keeps only its tree, but the tests want the names *)
    names-: POINTER TO ARRAY OF String;
    count-: INTEGER;  (* the entries: the C's nchtab *)
    added: INTEGER;  (* the names added: the C's nch *)
    utf8-: BOOLEAN;  (* "locale" read as tab.utf8 *)
    lp-: BOOLEAN;  (* tab.lp: the C's tlp *)
    ansi-: BOOLEAN;  (* tab.ansi, -Tansi: poroff's own *)
    table: ARRAY Buckets OF Name
  END;
  (* The file, as the C's codestr and nread: buf[0 .. len - 1], and a
     0X after *)
  Text = RECORD
    buf: String;
    len, pos: LONGINT
  END;

PROCEDURE Hash(s-: ARRAY OF CHAR): INTEGER;
  VAR h, i: LONGINT;
BEGIN
  h := 0; i := 0;
  WHILE (i < LEN(s)) & (s[i] # 0X) DO
    h := (h * 31 + ORD(s[i])) MOD Buckets; INC(i)
  END;
  RETURN SHORT(h)
END Hash;

(* Character SpecStart + i for the entry named name, or 0 if none
   (findch) *)
PROCEDURE Find*(t: Table; name-: ARRAY OF CHAR): INTEGER;
  VAR n: Name;
BEGIN
  n := t.table[Hash(name)];
  WHILE (n # NIL) & ~RoffStrings.Equal(n.name^, name) DO n := n.next END;
  IF n = NIL THEN RETURN 0 END;
  RETURN SpecStart + n.index
END Find;

(* Names the next character name, and gives it (addch). A name already
   there keeps its character, with bst's complaint, though the new one
   is still taken, as the C's is. *)
PROCEDURE Add*(t: Table; name-: ARRAY OF CHAR): INTEGER;
  VAR n: Name; h: INTEGER;
BEGIN
  IF Find(t, name) # 0 THEN
    RoffDiag.Start; RoffDiag.String("bst_add: Key does already exist");
    RoffDiag.Ln; RoffDiag.End
  ELSE
    h := Hash(name);
    NEW(n); n.name := RoffStrings.New(name); n.index := t.added;
    n.next := t.table[h]; t.table[h] := n
  END;
  INC(t.added);
  RETURN SpecStart + t.added - 1
END Add;

(* "<tool>: <what><path>", as errprint's, which has no line yet *)
PROCEDURE Fail(what-, path-: ARRAY OF CHAR);
BEGIN
  RoffDiag.Begin; RoffDiag.String(what); RoffDiag.String(path);
  RoffDiag.Ln; RoffDiag.End
END Fail;

(* The byte at pos, or 0X past the end *)
PROCEDURE At(VAR x: Text; pos: LONGINT): CHAR;
BEGIN
  IF (pos < 0) OR (pos >= x.len) THEN RETURN 0X END;
  RETURN x.buf[pos]
END At;

PROCEDURE Blank(ch: CHAR): BOOLEAN;
BEGIN
  RETURN (ch = " ") OR (ch = 09X) OR (ch = 0AX)
END Blank;

PROCEDURE IsDigit(ch: CHAR): BOOLEAN;
BEGIN
  RETURN (ch >= "0") & (ch <= "9")
END IsDigit;

PROCEDURE IsXDigit(ch: CHAR): BOOLEAN;
BEGIN
  RETURN IsDigit(ch) OR (ch >= "A") & (ch <= "F") OR (ch >= "a") & (ch <= "f")
END IsXDigit;

PROCEDURE Nibble(ch: CHAR): INTEGER;  (* hex2nibble, tdef.h *)
BEGIN
  IF IsDigit(ch) THEN RETURN ORD(ch) - ORD("0")
  ELSIF (ch >= "A") & (ch <= "F") THEN RETURN ORD(ch) - ORD("A") + 10
  ELSE RETURN ORD(ch) - ORD("a") + 10
  END
END Nibble;

(* Steps over blanks, then a word, a backslash taking the byte after it
   (skipstr) *)
PROCEDURE SkipStr(VAR x: Text);
BEGIN
  WHILE Blank(At(x, x.pos)) DO INC(x.pos) END;
  WHILE (x.pos < x.len) & ~Blank(x.buf[x.pos]) DO
    IF x.buf[x.pos] = "\" THEN INC(x.pos) END;
    INC(x.pos)
  END
END SkipStr;

(* The number after blanks, octal if it begins with 0 (getint) *)
PROCEDURE GetInt(VAR x: Text; VAR n: INTEGER);
  VAR base: INTEGER;
BEGIN
  WHILE Blank(At(x, x.pos)) DO INC(x.pos) END;
  IF At(x, x.pos) = "0" THEN base := 8 ELSE base := 10 END;
  n := 0;
  WHILE IsDigit(At(x, x.pos)) DO
    n := base * n + ORD(x.buf[x.pos]) - ORD("0"); INC(x.pos)
  END
END GetInt;

(* The string after blanks, a word or quoted, its escapes made (getstr),
   up to its first 0X, as the C's strlen takes it *)
PROCEDURE GetStr(VAR x: Text; VAR s: String);
  VAR b: String; n, i: LONGINT; quote: BOOLEAN; ch, c0, c1, c2: CHAR;

  PROCEDURE Put(ch: CHAR);
    VAR t: String; i: LONGINT;
  BEGIN
    IF n + 1 >= LEN(b^) THEN
      NEW(t, 2 * LEN(b^));
      FOR i := 0 TO n - 1 DO t[i] := b[i] END;
      b := t
    END;
    b[n] := ch; INC(n)
  END Put;

BEGIN
  NEW(b, 32); n := 0;
  WHILE Blank(At(x, x.pos)) DO INC(x.pos) END;
  quote := At(x, x.pos) = 22X;
  IF quote THEN INC(x.pos) END;
  LOOP
    IF x.pos >= x.len THEN EXIT END;
    ch := x.buf[x.pos];
    IF quote & (ch = 22X) THEN INC(x.pos); EXIT END;
    IF ~quote & Blank(ch) THEN EXIT END;
    IF ch # "\" THEN
      Put(ch); INC(x.pos)
    ELSE
      INC(x.pos);
      c0 := At(x, x.pos); c1 := At(x, x.pos + 1); c2 := At(x, x.pos + 2);
      IF IsDigit(c0) & IsDigit(c1) & IsDigit(c2) THEN
        (* the C keeps the low 8 bits of \777 *)
        Put(CHR(((ORD(c0) - ORD("0")) * 64 + (ORD(c1) - ORD("0")) * 8
          + ORD(c2) - ORD("0")) MOD 256));
        INC(x.pos, 2)
      ELSIF (c0 = "x") & IsXDigit(c1) & IsXDigit(c2) THEN
        Put(CHR(Nibble(c1) * 16 + Nibble(c2))); INC(x.pos, 2)
      ELSIF IsDigit(c0) THEN Put(CHR(ORD(c0) - ORD("0")))
      ELSIF c0 = "b" THEN Put(08X)
      ELSIF c0 = "n" THEN Put(0AX)
      ELSIF c0 = "r" THEN Put(0DX)
      ELSIF c0 = "t" THEN Put(09X)
      ELSE Put(c0)
      END;
      INC(x.pos)
    END
  END;
  b[n] := 0X;
  i := 0; WHILE b[i] # 0X DO INC(i) END;
  NEW(s, i + 1);
  FOR n := 0 TO i DO s[n] := b[n] END
END GetStr;

(* Reads the file into x; one that can't be read is empty *)
PROCEDURE Slurp(r: RoffInput.Reader; VAR x: Text);
BEGIN
  x.pos := 0;
  IF RoffInput.IsDirectory(r) THEN
    NEW(x.buf, 1); x.len := 0
  ELSE
    RoffInput.ReadAll(r, x.buf, x.len);
    IF r.failed THEN x.len := 0 END
  END;
  x.buf[x.len] := 0X
END Slurp;

(* Whether the text has a line "charset", ended by a newline, before
   its end or a NUL (ptinit's first pass) *)
PROCEDURE HasCharset(VAR x: Text): BOOLEAN;
  VAR start, p: LONGINT;
BEGIN
  p := 0;
  LOOP
    start := p;
    WHILE (x.buf[p] # 0X) & (x.buf[p] # 0AX) DO INC(p) END;
    IF x.buf[p] = 0X THEN RETURN FALSE END;
    IF (p - start = 7) & (x.buf[start] = "c") & (x.buf[start + 1] = "h")
        & (x.buf[start + 2] = "a") & (x.buf[start + 3] = "r")
        & (x.buf[start + 4] = "s") & (x.buf[start + 5] = "e")
        & (x.buf[start + 6] = "t") THEN
      RETURN TRUE
    END;
    WHILE x.buf[p] = 0AX DO INC(p) END
  END
END HasCharset;

(* Reads the header's 25 values, and the word "charset" after them *)
PROCEDURE Header(VAR x: Text; t: Table): BOOLEAN;
  VAR check: String;

  PROCEDURE Int(VAR n: INTEGER);
  BEGIN
    SkipStr(x); GetInt(x, n)
  END Int;

  PROCEDURE Str(VAR s: String);
  BEGIN
    SkipStr(x); GetStr(x, s)
  END Str;

BEGIN
  SkipStr(x);  (* the table's name *)
  Int(t.bset); Int(t.breset); Int(t.hor); Int(t.vert); Int(t.newline);
  Int(t.char); Int(t.em); Int(t.halfline); Int(t.adj);
  Str(t.twinit); Str(t.twrest); Str(t.twnl); Str(t.hlr); Str(t.hlf);
  Str(t.flr); Str(t.bdon); Str(t.bdoff); Str(t.iton); Str(t.itoff);
  Str(t.ploton); Str(t.plotoff); Str(t.up); Str(t.down); Str(t.right);
  Str(t.left);
  GetStr(x, check);
  RETURN check^ = "charset"
END Header;

(* Reads the character set's entries; FALSE if there are too many *)
PROCEDURE Charset(VAR x: Text; t: Table): BOOLEAN;
  VAR ch: CHAR; start, j, i: LONGINT; nl: BOOLEAN; name: String;
    w, k: INTEGER;
BEGIN
  nl := TRUE;
  WHILE x.pos < x.len DO
    LOOP
      ch := At(x, x.pos);
      IF ~Blank(ch) THEN EXIT END;
      IF ch = 0AX THEN nl := TRUE END;
      INC(x.pos)
    END;
    IF (ch = "#") & ~nl THEN  (* a comment after an entry *)
      WHILE (At(x, x.pos) # 0X) & (At(x, x.pos) # 0AX) DO INC(x.pos) END;
      WHILE At(x, x.pos) = 0AX DO INC(x.pos) END
    END;
    IF At(x, x.pos) = 0X THEN RETURN TRUE END;
    nl := FALSE;
    IF t.count + SpecStart >= NChars THEN RETURN FALSE END;
    start := x.pos; j := 0;
    LOOP
      ch := At(x, x.pos);
      IF (ch = " ") OR (ch = 09X) OR (x.pos >= x.len) THEN EXIT END;
      INC(x.pos); INC(j)
    END;
    IF (j = 1) & (x.buf[start] = "#") & (ch = " ") THEN
      (* a comment line *)
      WHILE (At(x, x.pos) # 0X) & (At(x, x.pos) # 0AX) DO INC(x.pos) END
    ELSE
      (* not RoffStrings.Sub, which stops at a NUL earlier in buf *)
      NEW(name, j + 1);
      FOR i := 0 TO j - 1 DO name[i] := x.buf[start + i] END;
      name[j] := 0X;
      INC(x.pos);
      WHILE (At(x, x.pos) = " ") OR (At(x, x.pos) = 09X) DO INC(x.pos) END;
      (* the byte less "0", in a signed char *)
      w := ORD(At(x, x.pos)); INC(x.pos);
      IF w >= 128 THEN DEC(w, 256) END;
      w := w - ORD("0");
      IF w < -128 THEN INC(w, 256) END;
      t.width[t.count + SpecStart] := w;
      WHILE (At(x, x.pos) = " ") OR (At(x, x.pos) = 09X) DO INC(x.pos) END;
      GetStr(x, t.codetab[t.count]);
      t.names[t.count] := name;
      INC(x.pos);
      INC(t.count);
      k := Add(t, name^)
    END
  END;
  RETURN TRUE
END Charset;

(* Reads the table for -T name from prefix + name (prefix the C's
   termtab: RoffData's tabDir and "/tab.", or -F's), "locale" as
   "utf8" if utf8Locale, else as "lp"; "ansi" as itself, UTF-8 if
   utf8Locale. Gives 0 and the table, or, with
   the C's message, the status the tool exits with (255 if the file
   can't be opened, 1 if the table is wrong) and t NIL. *)
PROCEDURE Read*(prefix-, name-: ARRAY OF CHAR; utf8Locale: BOOLEAN;
    VAR t: Table): INTEGER;
  VAR path: String; r: RoffInput.Reader; err: UnixErrors.Error;
    x: Text; i: INTEGER; status: INTEGER;
BEGIN
  NEW(t);
  t.utf8 := FALSE; t.lp := FALSE; t.ansi := FALSE;
  IF name = "ansi" THEN
    path := RoffStrings.Concat(prefix, name);
    t.utf8 := utf8Locale; t.ansi := TRUE
  ELSIF name # "locale" THEN
    path := RoffStrings.Concat(prefix, name);
    t.lp := name = "lp"
  ELSIF utf8Locale THEN
    path := RoffStrings.Concat(prefix, "utf8"); t.utf8 := TRUE
  ELSE
    path := RoffStrings.Concat(prefix, "lp"); t.lp := TRUE
  END;
  IF ~RoffInput.Open(path^, r, err) THEN
    Fail("cannot open ", path^); t := NIL; RETURN 255
  END;
  Slurp(r, x);
  RoffInput.Close(r);
  FOR i := 0 TO Buckets - 1 DO t.table[i] := NIL END;
  NEW(t.codetab, NChars - SpecStart);
  NEW(t.names, NChars - SpecStart);
  FOR i := 0 TO NChars - SpecStart - 1 DO
    t.codetab[i] := NIL; t.names[i] := NIL
  END;
  NEW(t.width, NChars);
  FOR i := 0 TO NChars - 1 DO t.width[i] := 0 END;
  FOR i := 0 TO SpecStart - 1 DO t.width[i] := 1 END;
  t.count := 0; t.added := 0;
  status := 0;
  IF ~HasCharset(x) THEN
    Fail("Unexpected end of ", path^); status := 1
  ELSIF ~Header(x, t) THEN
    Fail("device table apparently curdled", ""); status := 1
  ELSIF ~Charset(x, t) THEN
    Fail("too many names in charset for ", path^); status := 1
  END;
  IF status # 0 THEN t := NIL END;
  RETURN status
END Read;

END TroffTerm.
