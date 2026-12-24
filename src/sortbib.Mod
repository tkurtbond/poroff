MODULE sortbib;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* sortbib: the records of bibliographic databases written sorted by
   their authors, dates, titles or other fields.

   Ported from heirloom-doctools' refer/sortbib.c, at 2e9b0c6, under
   its licence, the Regents of the University of California's
   (LICENSE.d/BERKELEY.LICENSE). Its header:

	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T
	  All Rights Reserved

	Copyright (c) 1980 Regents of the University of California.
	All rights reserved. The Berkeley software License Agreement
	specifies the terms and conditions for redistribution.

	Copyright (c) 1983, 1984 1985, 1986, 1987, 1988, Sun Microsystems, Inc.
	All Rights Reserved.

	from OpenSolaris "sortbib.c	1.6	05/06/02 SMI"

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

	Sccsid @(#)sortbib.c	1.3 (gritter) 10/22/05

   What sortbib does, as the C's:
   - sortbib [-sKEYS] database ...: -s is taken only as the first of
     two or more arguments; its keys are up to four field letters, AD
     if none are given, A+ meaning every author, not the first alone.
     With no argument, a usage on standard output, and status 1; a
     file that can't be opened gets perror's message, and status 1,
     before anything is written.
   - A record begins at a file's first line, and at each blank line
     or each line beginning .[, whichever of the two the databases
     show first (the mode holding for every file after); its key is
     made from the lines beginning %: %A as the surname (the last of
     the line's first eight words, or the one before it if that ends
     with a comma, the comma dropped and the last word with it) then
     the given names, %Q as it is for A, %D as the year then the
     month, %T and %J without a leading article (The, A, An, Le, La,
     Der, Die, Das, El, Den), any other field its words, each field's
     words run together.
   - The records are written as they are in the files, sorted by
     their keys as sort +4f +0n +1n sorts the C's list of them (case
     folded, ties kept in the order of the files and the records);
     with blank lines between records, one is written before a
     record that has none. A blank line just before the end of a file
     is no record; other blank lines after the first in a run are
     each a record with no key.

   What poroff does differently (PLAN.md, Phase 13.2):
   - The records are sorted in the process, as sort -f sorts in
     C.UTF-8 (#6b of Phase 13.1), every letter's case folded (RefFold,
     chunk 2's #2b), so they come out sorted on Fedora, where GNU sort
     refuses the C's +4f and the C writes them as they are.
   - Every word of a % line counts (chunk 2's #3b); the C's sscanf
     takes the first eight, so the surname of a %A line of nine words
     is its eighth.
   - Records, lines and keys of any length, and any number of
     databases (#4b of Phase 13.1); the C stops at a record of more
     than 8 × BUFSIZ bytes or at a 17th database, takes a line of
     more than BUFSIZ bytes as several, and cuts a word at BUF/4
     bytes.
   - Only the letters given are keys: the C compares a field's letter
     with the bytes after the last of them too, the string's
     terminator (so a line beginning "% " is a field of the third key
     by default) and what lies past it (decision 11).
   - -s with no letters sorts by AD, where the C writes into its
     constant and crashes; an empty file has no record, where the C
     reads a line it never read and stops with "sortbib: Success"; a
     %A line with no words is its own surname, %A, where the C reads
     before its array of words (decision 11).
   - -A folds the case of the ASCII letters alone, as sort -f does in
     the C locale, and -U every letter's, the default (chunk 2's #2b,
     the user's #1a #2a); the usage lists them. Like -s, each is taken
     only before at least one database, and the options may come in
     any order, where the C takes only a first argument of -s.
   - No temporary file in /tmp, and no sort run. *)

IMPORT S := RoffStrings, T := RefText, RefFold, RoffInput, RoffOut,
  RoffDiag, RoffArgs, UnixErrors;

CONST
  NKeys = 4;	(* the fields of a key *)

TYPE
  Record = RECORD
    file: LONGINT;	(* the database's number *)
    offset, length: LONGINT;	(* where it is in the database *)
    key: S.String;	(* its fields, joined by spaces *)
    folded: S.String	(* key, its case folded as sort -f's (RefFold) *)
  END;
  Records = POINTER TO ARRAY OF Record;
  Texts = POINTER TO ARRAY OF T.Buffer;

VAR
  keystr: S.String;	(* the key's field letters *)
  multauth: BOOLEAN;	(* A+: every author, not the first alone *)
  oneauth: BOOLEAN;	(* the record has had its first author *)
  rsmode: INTEGER;	(* 0 none yet, 1 blank lines, 2 .[ *)
  recs: Records; nrecs: LONGINT;
  texts: Texts;
  fld: ARRAY NKeys OF T.Buffer;

PROCEDURE Usage;
BEGIN
  RoffOut.String("Usage:  sortbib [-A|-U] [-sKEYS] database [...]"); RoffOut.Ln;
  RoffOut.Char(09X); RoffOut.String("-s: sort by fields in KEYS (default is AD)");
  RoffOut.Ln;
  RoffOut.Char(09X); RoffOut.String("-A: fold the case of ASCII letters only");
  RoffOut.Ln;
  RoffOut.Char(09X); RoffOut.String("-U: fold the case of every letter (the default)");
  RoffOut.Ln;
  RoffDiag.Exit(1)
END Usage;

(* The letters of k with each + taken out, multauth set if there was
   one, as eval *)
PROCEDURE Eval(k-: ARRAY OF CHAR): S.String;
  VAR i, j: LONGINT; r: S.String;
BEGIN
  r := S.New(k); i := 0; j := 0;
  LOOP
    IF k[i] = 0X THEN EXIT END;
    IF k[i] = "+" THEN multauth := TRUE; INC(i) END;
    IF k[i] = 0X THEN EXIT END;
    r[j] := k[i]; INC(i); INC(j)
  END;
  r[j] := 0X;
  RETURN r
END Eval;

(* Whether s is an article, as article *)
PROCEDURE Article(s-: ARRAY OF CHAR): BOOLEAN;
BEGIN
  RETURN S.Equal(s, "The") OR S.Equal(s, "A") OR S.Equal(s, "An") OR
    S.Equal(s, "Le") OR S.Equal(s, "La") OR S.Equal(s, "Der") OR
    S.Equal(s, "Die") OR S.Equal(s, "Das") OR S.Equal(s, "El") OR
    S.Equal(s, "Den")
END Article;

PROCEDURE IsSpace(ch: CHAR): BOOLEAN;
BEGIN
  RETURN (ch = " ") OR (ch >= 09X) & (ch <= 0DX)
END IsSpace;

(* The fields of the % line text[from, to) added to the key's fields,
   as parse *)
PROCEDURE Parse(text-: ARRAY OF CHAR; from, to: LONGINT);
  VAR wd, b: POINTER TO ARRAY OF S.String; n, i, j, k, start: LONGINT;
    letter: CHAR;

  (* Whether s ends with a comma, which is taken off, as endcomma *)
  PROCEDURE EndComma(s: S.String): BOOLEAN;
    VAR l: LONGINT;
  BEGIN
    l := S.Length(s^);
    IF (l > 0) & (s[l - 1] = ",") THEN s[l - 1] := 0X; RETURN TRUE END;
    RETURN FALSE
  END EndComma;

  PROCEDURE Add(b: T.Buffer; s: S.String);
  BEGIN
    T.String(b, s^)
  END Add;

BEGIN
  (* the words, as sscanf's %s, but all of them (#3b), up to a 0X;
     two empty ones after them, for wd[1] of a line of one word *)
  NEW(wd, 8);
  n := 0; i := from;
  WHILE (i < to) & (text[i] # 0X) DO
    WHILE (i < to) & IsSpace(text[i]) DO INC(i) END;
    IF (i < to) & (text[i] # 0X) THEN
      start := i;
      WHILE (i < to) & (text[i] # 0X) & ~IsSpace(text[i]) DO INC(i) END;
      IF n + 2 >= LEN(wd^) THEN
        NEW(b, 2 * LEN(wd^));
        FOR j := 0 TO n - 1 DO b[j] := wd[j] END;
        wd := b
      END;
      wd[n] := S.Sub(text, start, i - start); INC(n)
    END
  END;
  FOR i := n TO LEN(wd^) - 1 DO wd[i] := S.New("") END;
  letter := wd[0][1];
  i := 0;
  WHILE i < S.Length(keystr^) DO
    IF i >= NKeys THEN RETURN END;
    IF letter = keystr[i] THEN
      IF letter = "A" THEN
        IF oneauth & ~multauth THEN RETURN END;	(* the C's break *)
        IF oneauth THEN T.String(fld[i], "~~") END;
        (* the surname, then the given names *)
        IF (n < 2) OR ~EndComma(wd[n - 2]) THEN Add(fld[i], wd[n - 1])
        ELSE Add(fld[i], wd[n - 2]); DEC(n)
        END;
        T.Char(fld[i], " ");
        FOR j := 1 TO n - 2 DO Add(fld[i], wd[j]) END;
        oneauth := TRUE
      ELSIF letter = "D" THEN
        Add(fld[i], wd[n - 1]);	(* the year *)
        IF n > 2 THEN Add(fld[i], wd[1]) END	(* the month *)
      ELSIF (letter = "T") OR (letter = "J") THEN
        k := 1;
        IF Article(wd[1]^) THEN INC(k) END;
        FOR j := k TO n - 1 DO Add(fld[i], wd[j]) END
      ELSE
        FOR j := 1 TO n - 1 DO Add(fld[i], wd[j]) END
      END
    ELSIF (letter = "Q") & (keystr[i] = "A") THEN
      (* a corporate author, not reversed *)
      FOR j := 1 TO n - 1 DO Add(fld[i], wd[j]) END
    END;
    INC(i)
  END
END Parse;

(* A record of file f, text[offset, offset + length), with the key's
   fields, as the line sortbib writes for sort *)
PROCEDURE AddRecord(f, offset, length: LONGINT);
  VAR new: Records; i: LONGINT; key: T.Buffer;
BEGIN
  IF nrecs = LEN(recs^) THEN
    NEW(new, 2 * nrecs);
    FOR i := 0 TO nrecs - 1 DO new[i] := recs[i] END;
    recs := new
  END;
  key := T.New();
  FOR i := 0 TO NKeys - 1 DO
    IF i > 0 THEN T.Char(key, " ") END;
    T.Bytes(key, fld[i].s^, 0, fld[i].len)
  END;
  recs[nrecs].file := f; recs[nrecs].offset := offset;
  recs[nrecs].length := length; recs[nrecs].key := T.Copy(key);
  recs[nrecs].folded := RefFold.Fold(recs[nrecs].key^);
  INC(nrecs)
END AddRecord;

PROCEDURE ClearFields;
  VAR i: LONGINT;
BEGIN
  FOR i := 0 TO NKeys - 1 DO T.Clear(fld[i]) END;
  oneauth := FALSE
END ClearFields;

(* The records of database f, as the C's sortbib *)
PROCEDURE ReadRecords(f: LONGINT);
  VAR text: T.Buffer; pos, end, offset, lastoffset, recno: LONGINT;
    newrec: BOOLEAN; first: CHAR;
BEGIN
  text := texts[f];
  IF text.len = 0 THEN RETURN END;	(* decision 11: no record *)
  pos := 0; lastoffset := 0; recno := 0; newrec := FALSE; first := 0X;
  ClearFields;
  WHILE pos < text.len DO
    offset := pos; end := pos;
    WHILE (end < text.len) & (text.s[end] # 0AX) DO INC(end) END;
    IF end < text.len THEN INC(end) END;
    first := text.s[pos];
    IF recno = 0 THEN newrec := TRUE END;
    IF first = 0AX THEN
      IF rsmode = 0 THEN rsmode := 1 END;
      IF rsmode = 1 THEN newrec := TRUE END
    END;
    IF (first = ".") & (pos + 1 < end) & (text.s[pos + 1] = "[") THEN
      IF rsmode = 0 THEN rsmode := 2 END;
      IF rsmode = 2 THEN newrec := TRUE END
    END;
    IF newrec THEN
      newrec := FALSE;
      IF recno > 0 THEN AddRecord(f, lastoffset, offset - lastoffset) END;
      INC(recno);
      ClearFields;
      lastoffset := offset
    END;
    IF first = "%" THEN Parse(text.s^, pos, end) END;
    pos := end
  END;
  (* a blank line just before the end is no record *)
  IF first # 0AX THEN AddRecord(f, lastoffset, text.len - lastoffset) END
END ReadRecords;

(* Whether record a comes before record b, as sort +4f +0n +1n orders
   their lines in C.UTF-8: the keys with their case folded (RefFold),
   then the database, then the offset *)
PROCEDURE Before(VAR a, b: Record): BOOLEAN;
  VAR c: INTEGER;
BEGIN
  c := RefFold.Compare(a.folded^, b.folded^);
  IF c # 0 THEN RETURN c < 0 END;
  IF a.file # b.file THEN RETURN a.file < b.file END;
  RETURN a.offset < b.offset
END Before;

(* The records sorted, in a merge sort *)
PROCEDURE Sort;
  VAR tmp: Records;

  PROCEDURE Merge(lo, hi: LONGINT);
    VAR mid, i, j, k: LONGINT;
  BEGIN
    IF hi - lo < 2 THEN RETURN END;
    mid := (lo + hi) DIV 2;
    Merge(lo, mid); Merge(mid, hi);
    i := lo; j := mid; k := lo;
    WHILE (i < mid) & (j < hi) DO
      IF Before(recs[j], recs[i]) THEN tmp[k] := recs[j]; INC(j)
      ELSE tmp[k] := recs[i]; INC(i)
      END;
      INC(k)
    END;
    WHILE i < mid DO tmp[k] := recs[i]; INC(i); INC(k) END;
    WHILE j < hi DO tmp[k] := recs[j]; INC(j); INC(k) END;
    FOR k := lo TO hi - 1 DO recs[k] := tmp[k] END
  END Merge;

BEGIN
  IF nrecs < 2 THEN RETURN END;
  NEW(tmp, nrecs);
  Merge(0, nrecs)
END Sort;

(* The records written as they are in the databases, as deliver *)
PROCEDURE Deliver;
  VAR i, j: LONGINT; text: T.Buffer;
BEGIN
  FOR i := 0 TO nrecs - 1 DO
    text := texts[recs[i].file];
    IF (rsmode = 1) & (text.s[recs[i].offset] # 0AX) THEN RoffOut.Ln END;
    FOR j := recs[i].offset TO recs[i].offset + recs[i].length - 1 DO
      RoffOut.Char(text.s[j])
    END
  END
END Deliver;

VAR
  k, first: INTEGER; i: LONGINT; a: S.String;
  r: RoffInput.Reader; err: UnixErrors.Error;

BEGIN
  IF RoffArgs.count = 1 THEN Usage END;
  keystr := S.New("AD"); multauth := FALSE; rsmode := 0;
  first := 1;
  (* the options, each before at least one database, as the C takes
     its -s *)
  LOOP
    IF first >= RoffArgs.count - 1 THEN EXIT END;
    a := RoffArgs.Get(first);
    IF (a[0] = "-") & (a[1] = "s") THEN
      IF a[2] # 0X THEN a := S.Sub(a^, 2, S.Length(a^) - 2); keystr := Eval(a^)
      ELSE keystr := Eval("AD")
      END
    ELSIF (a[0] = "-") & (a[1] = "A") & (a[2] = 0X) THEN RefFold.unicode := FALSE
    ELSIF (a[0] = "-") & (a[1] = "U") & (a[2] = 0X) THEN RefFold.unicode := TRUE
    ELSE EXIT
    END;
    INC(first)
  END;
  (* every database opened, as the C's fopens, before any is read *)
  NEW(texts, RoffArgs.count - first);
  FOR k := first TO RoffArgs.count - 1 DO
    a := RoffArgs.Get(k);
    IF ~RoffInput.Open(a^, r, err) THEN
      RoffDiag.Start; RoffDiag.String(err.text); RoffDiag.Ln; RoffDiag.End;
      RoffDiag.Exit(1)
    END;
    texts[k - first] := T.New(); T.ReadAll(r, texts[k - first]);
    RoffInput.Close(r)
  END;
  FOR i := 0 TO NKeys - 1 DO fld[i] := T.New() END;
  NEW(recs, 64); nrecs := 0;
  FOR i := 0 TO LEN(texts^) - 1 DO ReadRecords(i) END;
  Sort;
  Deliver;
  RoffDiag.Exit(0)
END sortbib.
