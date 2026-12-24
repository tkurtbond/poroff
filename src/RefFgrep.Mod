MODULE RefFgrep;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* RefFgrep: refer's own fgrep, which finds the records holding all of
   a query's words (or the number of them asked for), in a record of
   text or, a line at a time, in a file of keys.

   Ported from heirloom-doctools' refer/glue5.c (fgrep, execute,
   cgotofn, gch, overflo, cfail, new), at 2e9b0c6, under its licence,
   the Regents of the University of California's
   (LICENSE.d/BERKELEY.LICENSE). Its header:

	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T
	  All Rights Reserved

	Copyright (c) 1980 Regents of the University of California.
	All rights reserved. The Berkeley software License Agreement
	specifies the terms and conditions for redistribution.

	Copyright (c) 1983, 1984 1985, 1986, 1987, 1988, Sun Microsystems, Inc.
	All Rights Reserved.

	from OpenSolaris "glue5.c	1.4	05/06/02 SMI"

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

   The C makes an Aho-Corasick machine of the words and runs the text,
   its upper-case letters made lower case, through it, a word found
   when a node that ends one is reached, a node counting once in a
   record or line. poroff keeps what it finds, a word found anywhere
   in the text, the text in lower case and the words as given, and
   counted once however often it is there, and how a line found in a
   file is written, whole, with a newline if it has none. It finds
   them by plain search, which finds exactly what the machine means
   to, where the C's (PLAN.md, Phase 13.1, chunk 1):
   - makes its fail links only from the siblings of the node failed
     to, not from the chain of fail links, stopping at the first
     sibling whose child has one, so it misses some words and its fail
     links lead into others (#2b);
   - after a word is found reads the byte that ended it again, from
     the node it reached, not the one before (#2b);
   - counts a word given twice, or one that begins another given
     before it, once among the words, though the caller asks for all
     it gave, so such a query finds nothing (#1b): poroff's words are
     made distinct, and all of them asked for;
   - stops at 700 nodes with "wordlist too large", at 400 in the
     queue that makes the fail links, overflows at 50 nodes found,
     reads the 0X after a record as a byte of it, and reads its text
     from standard input through a buffer of 2*BUFSIZ bytes that a
     long line overruns (decision 11, #6b). *)

IMPORT S := RoffStrings, T := RefText, RoffDiag;

TYPE
  Machine* = POINTER TO MachineDesc;
  MachineDesc = RECORD
    words: POINTER TO ARRAY OF S.String;	(* distinct, none empty *)
    numWords-: LONGINT
  END;

(* The search for words[0 .. n-1], each once; with none, "bad fgrep
   call" and exit status 2, as the C *)
PROCEDURE New*(VAR words: ARRAY OF S.String; n: LONGINT): Machine;
  VAR m: Machine; i, j: LONGINT; dup: BOOLEAN;
BEGIN
  IF n <= 0 THEN
    RoffDiag.Start; RoffDiag.String("bad fgrep call"); RoffDiag.Ln;
    RoffDiag.End; RoffDiag.Exit(2)
  END;
  NEW(m); NEW(m.words, n); m.numWords := 0;
  FOR i := 0 TO n - 1 DO
    IF words[i][0] # 0X THEN
      dup := FALSE;
      FOR j := 0 TO m.numWords - 1 DO
        IF S.Equal(m.words[j]^, words[i]^) THEN dup := TRUE END
      END;
      IF ~dup THEN m.words[m.numWords] := words[i]; INC(m.numWords) END
    END
  END;
  RETURN m
END New;

PROCEDURE Lower(ch: CHAR): CHAR;
BEGIN
  IF T.IsUpper(ch) THEN RETURN CHR(ORD(ch) + 32) END;
  RETURN ch
END Lower;

(* Whether text[from .. to-1], in lower case, holds w *)
PROCEDURE Holds(text-: ARRAY OF CHAR; from, to: LONGINT; w-: ARRAY OF CHAR): BOOLEAN;
  VAR i, k: LONGINT;
BEGIN
  i := from;
  WHILE i < to DO
    k := 0;
    WHILE (w[k] # 0X) & (i + k < to) & (Lower(text[i + k]) = w[k]) DO INC(k) END;
    IF w[k] = 0X THEN RETURN TRUE END;
    INC(i)
  END;
  RETURN FALSE
END Holds;

(* Whether text[from .. to-1] holds need of the words *)
PROCEDURE Enough(m: Machine; text-: ARRAY OF CHAR; from, to, need: LONGINT): BOOLEAN;
  VAR i, found: LONGINT;
BEGIN
  found := 0;
  FOR i := 0 TO m.numWords - 1 DO
    IF Holds(text, from, to, m.words[i]^) THEN INC(found) END
  END;
  RETURN found >= need
END Enough;

(* Whether text[0 .. len-1] holds need of the words (all of them if
   need is 0), as fgrep -r -n need -i text len words *)
PROCEDURE Record*(m: Machine; text-: ARRAY OF CHAR; len, need: LONGINT): BOOLEAN;
BEGIN
  IF need = 0 THEN need := m.numWords END;
  RETURN Enough(m, text, 0, len, need)
END Record;

(* The lines of text[0 .. len-1] that hold need of the words (all of
   them if need is 0), appended to out, each with a newline, as fgrep
   -n need words reading text *)
PROCEDURE Lines*(m: Machine; text-: ARRAY OF CHAR; len, need: LONGINT;
    out: T.Buffer);
  VAR start, end: LONGINT;
BEGIN
  IF need = 0 THEN need := m.numWords END;
  start := 0;
  WHILE start < len DO
    end := start;
    WHILE (end < len) & (text[end] # 0AX) DO INC(end) END;
    IF Enough(m, text, start, end, need) THEN
      T.Bytes(out, text, start, end - start); T.Char(out, 0AX)
    END;
    start := end + 1
  END
END Lines;

END RefFgrep.
