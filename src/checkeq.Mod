MODULE checkeq;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* checkeq: reports eqn's delimiters and .EQ/.EN pairs left unmatched
   in troff input.

   Ported from heirloom-doctools' eqn/checkeq.d/checkeq.c (main,
   check), at 2e9b0c6, under its licence, the Regents of the
   University of California's (LICENSE.d/BERKELEY.LICENSE). Its header:

	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T
	  All Rights Reserved

	Copyright (c) 1980 Regents of the University of California.
	All rights reserved. The Berkeley software License Agreement
	specifies the terms and conditions for redistribution.

	Copyright 2004 Sun Microsystems, Inc.  All rights reserved.
	Use is subject to license terms.

	from OpenSolaris "checkeq.c	1.6	05/06/02 SMI"

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

   What the C does, which this keeps, including what its manual page
   doesn't say:
   - There are no options: every argument is a file, read in turn
     after a line "<file>:"; with none, standard input is read, with no
     such line. A file that can't be opened gets perror's message, and
     checkeq stops there, with status 1.
   - The delimiter starts as "$" and is kept from one file to the
     next. A line "delim" inside .EQ sets it to the first character
     after it that isn't a blank (a tab or the newline counts), or
     turns it off for "of"; it is counted on its own line too.
   - A line is read up to a 0X in it, as the C's string is.
   - A directory is read as an empty file, as on Linux, where the C's
     getline fails on it at once.

   What it changes (the user's #2b, 2026-12-13): the delimiter is a
   whole UTF-8 character, counted and written whole, as eqn's in-line
   delimiters are (#1b, EqnIo). The C's is a byte: after "delim éé" it
   counted the first byte of "é" and wrote it alone. *)

IMPORT UnixErrors, RoffInput, RoffOut, RoffDiag, RoffArgs,
  S := RoffStrings;

CONST
  StdinName = "-";

VAR
  (* the delimiter, a UTF-8 character of dlen bytes; dlen is 0 when it
     is off, and then it is written as two 0Xs, as the C's 0 is *)
  delim: ARRAY 5 OF CHAR;
  dlen: INTEGER;

(* The delimiter twice, as the C's "%c%c" *)
PROCEDURE Delims;
BEGIN
  IF dlen = 0 THEN RoffOut.Char(0X); RoffOut.Char(0X)
  ELSE RoffOut.String(delim); RoffOut.String(delim)
  END
END Delims;

(* The length of the UTF-8 character at s[i]: 1 if it isn't one, or is
   cut short *)
PROCEDURE Utf8Len(s-: ARRAY OF CHAR; i: INTEGER): INTEGER;
  VAR c, n, k: INTEGER;
BEGIN
  c := ORD(s[i]);
  IF c >= 0F0H THEN n := 4 ELSIF c >= 0E0H THEN n := 3
  ELSIF c >= 0C0H THEN n := 2 ELSE n := 1
  END;
  k := 1;
  WHILE (k < n) & (i + k < LEN(s)) & (ORD(s[i + k]) DIV 40H = 2) DO
    INC(k)
  END;
  RETURN k
END Utf8Len;

(* Whether the delimiter is at line[i] *)
PROCEDURE AtDelim(line-: ARRAY OF CHAR; i: INTEGER): BOOLEAN;
  VAR k: INTEGER;
BEGIN
  IF dlen = 0 THEN RETURN FALSE END;
  k := 0;
  WHILE (k < dlen) & (line[i + k] = delim[k]) DO INC(k) END;
  RETURN k = dlen
END AtDelim;

(* ", line <n>" and the newline *)
PROCEDURE AtLine(n: INTEGER);
BEGIN
  RoffOut.String(", line "); RoffOut.Int(n); RoffOut.Ln
END AtLine;

(* "   <n> line <delims>, lines <from>-<to>" *)
PROCEDURE Lines(from, to: INTEGER);
BEGIN
  RoffOut.String("   "); RoffOut.Int(to - from + 1);
  RoffOut.String(" line "); Delims;
  RoffOut.String(", lines "); RoffOut.Int(from); RoffOut.Char("-");
  RoffOut.Int(to); RoffOut.Ln
END Lines;

(* Whether line begins with s *)
PROCEDURE Begins(line-, s-: ARRAY OF CHAR): BOOLEAN;
  VAR i: INTEGER;
BEGIN
  i := 0;
  WHILE s[i] # 0X DO
    IF line[i] # s[i] THEN RETURN FALSE END;
    INC(i)
  END;
  RETURN TRUE
END Begins;

(* Checks r's lines (the C's check) *)
PROCEDURE Check(r: RoffInput.Reader);
  VAR
    line: S.String; len: LONGINT; i, k: INTEGER;
    (* the line where an odd count of delimiters began, or 0 *)
    start: INTEGER;
    lineNo: INTEGER;
    (* .EQs seen since the last .EN *)
    eq: INTEGER;
    (* the delimiters on this line, and since an even count *)
    ndel, totdel: INTEGER;
BEGIN
  start := 0; eq := 0; lineNo := 0; totdel := 0; line := NIL;
  IF RoffInput.IsDirectory(r) THEN RETURN END;
  WHILE RoffInput.ReadLine(r, line, len) DO
    INC(lineNo);
    ndel := 0; i := 0;
    WHILE line[i] # 0X DO
      IF AtDelim(line^, i) THEN INC(ndel); INC(i, dlen) ELSE INC(i) END
    END;
    IF Begins(line^, ".EQ") THEN
      IF eq > 0 THEN RoffOut.String("   Spurious EQ"); AtLine(lineNo) END;
      INC(eq);
      IF totdel # 0 THEN
        RoffOut.String("   EQ in "); Delims; AtLine(lineNo)
      END
    ELSIF Begins(line^, ".EN") THEN
      IF eq = 0 THEN
        RoffOut.String("   Spurious EN"); AtLine(lineNo)
      ELSE
        eq := 0
      END;
      IF totdel > 0 THEN
        RoffOut.String("   EN in "); Delims; AtLine(lineNo)
      END;
      start := 0
    ELSIF (eq # 0) & Begins(line^, "delim") THEN
      i := 5;
      WHILE line[i] = " " DO INC(i) END;
      IF line[i] # 0X THEN
        IF (line[i] = "o") & (line[i + 1] = "f") THEN
          dlen := 0
        ELSE
          dlen := Utf8Len(line^, i);
          FOR k := 0 TO dlen - 1 DO delim[k] := line[i + k] END
        END;
        delim[dlen] := 0X
      END;
      IF dlen = 0 THEN
        RoffOut.String("   Delim off"); AtLine(lineNo)
      ELSE
        RoffOut.String("   New delims "); Delims; AtLine(lineNo)
      END
    END;
    IF (ndel > 0) & (eq > 0) THEN
      RoffOut.String("   "); Delims; RoffOut.String(" in EQ");
      AtLine(lineNo)
    END;
    IF ndel # 0 THEN
      INC(totdel, ndel);
      IF ODD(totdel) THEN
        IF start = 0 THEN
          start := lineNo
        ELSE
          Lines(start, lineNo); start := lineNo
        END
      ELSE
        IF start > 0 THEN Lines(start, lineNo); start := 0 END;
        totdel := 0
      END
    END
  END;
  IF totdel # 0 THEN
    RoffOut.String("   Unfinished "); Delims; RoffOut.Ln
  END;
  IF eq # 0 THEN RoffOut.String("   Unfinished EQ"); RoffOut.Ln END
END Check;

VAR
  i: INTEGER; arg: S.String; r: RoffInput.Reader; err: UnixErrors.Error;

BEGIN
  delim := "$"; dlen := 1;
  IF RoffArgs.count = 1 THEN
    Check(RoffInput.OpenStdin(StdinName))
  ELSE
    FOR i := 1 TO RoffArgs.count - 1 DO
      arg := RoffArgs.Get(i);
      IF ~RoffInput.Open(arg^, r, err) THEN
        RoffOut.Flush;
        RoffDiag.Start; RoffDiag.String(err.text); RoffDiag.Ln;
        RoffDiag.End;
        RoffDiag.Exit(1)
      END;
      RoffOut.String(arg^); RoffOut.Char(":"); RoffOut.Ln;
      Check(r);
      RoffInput.Close(r)
    END
  END;
  RoffDiag.Exit(0)
END checkeq.
