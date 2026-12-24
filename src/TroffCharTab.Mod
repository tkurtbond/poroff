MODULE TroffCharTab;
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
 * Copyright 2004 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "n1.c	1.25	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)n1.c	1.144 (gritter) 8/19/08
 *)
(*
 * Changes Copyright (c) 2014 Carsten Kunze <carsten.kunze at arcor.de>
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
(* TroffCharTab: the tables of .char's characters, which getch,
   width, the output and the line builder read. From n1.c: chartab,
   fchartab, charout and its struct charout, prepchar's charcount.
   CDDL, as they are. The requests that fill them, and setchar and
   \Z, which make a character's charout, are TroffCharReqs'.

   The C's charout is grown by 32 and indexed by a CHAR's size bits,
   and code following a CHAR to its character reads it unchecked; Ch
   here stops at an index never made (decision 11). *)

IMPORT C := TroffChars, Ma := TroffMacros;

TYPE
  Tchar = C.Tchar;
  Tchars* = POINTER TO ARRAY OF Tchar;

  (* struct charout: a character set by setchar or \Z, as a CHAR's
     number names it *)
  CharOut* = RECORD
    op*: Ma.Body;  (* its output, as a diversion's, ended by a 0 *)
    width*, height*, depth*: INTEGER;
    ch*: Tchar  (* the character it stands for, 0 for \Z's text *)
  END;
  CharOuts = POINTER TO ARRAY OF CharOut;
  Texts = POINTER TO ARRAY OF Tchars;
  Flags = POINTER TO ARRAY OF BOOLEAN;

VAR
  (* chartab: .char's text for a character, ended by its newline; NIL
     if none. fchartab: defined by .fchar, used only if no font has
     it. Both indexed by the code, and as long as each other. *)
  chartab*: Texts;
  fchartab*: Flags;
  charout*: CharOuts;
  count: INTEGER;  (* the entries of charout made, so far *)
  charcount: INTEGER;  (* prepchar's: the next to make *)

(* chartab and fchartab made long enough for codes below n *)
PROCEDURE Grow*(n: INTEGER);
VAR t: Texts; f: Flags;
  i, m: INTEGER;
BEGIN
  IF (chartab # NIL) & (n <= LEN(chartab^)) THEN RETURN END;
  m := 256;
  WHILE m < n DO m := m * 2 END;
  NEW(t, m); NEW(f, m);
  FOR i := 0 TO m - 1 DO t[i] := NIL; f[i] := FALSE END;
  IF chartab # NIL THEN
    FOR i := 0 TO SHORT(LEN(chartab^)) - 1 DO
      t[i] := chartab[i]; f[i] := fchartab[i]
    END
  END;
  chartab := t; fchartab := f
END Grow;

(* chartab[k], or NIL past the table *)
PROCEDURE Text*(k: INTEGER): Tchars;
BEGIN
  IF (chartab # NIL) & (k >= 0) & (k < LEN(chartab^)) THEN
    RETURN chartab[k]
  END;
  RETURN NIL
END Text;

(* fchartab[k], or FALSE past the table *)
PROCEDURE Fallback*(k: INTEGER): BOOLEAN;
BEGIN
  RETURN (fchartab # NIL) & (k >= 0) & (k < LEN(fchartab^))
    & fchartab[k]
END Fallback;

(* chartab[k] := t; fchartab[k] := f, the tables grown to hold k *)
PROCEDURE Define*(k: INTEGER; t: Tchars; f: BOOLEAN);
BEGIN
  Grow(k + 1);
  chartab[k] := t; fchartab[k] := f
END Define;

(* chartab[k] := t, where k is in the table *)
PROCEDURE SetText*(k: INTEGER; t: Tchars);
BEGIN
  IF (chartab # NIL) & (k >= 0) & (k < LEN(chartab^)) THEN
    chartab[k] := t
  END
END SetText;

(* prepchar's: a new charout entry, zeroed; its number. As in the C,
   the count wraps at the size bits' 2^23, reusing the first
   entries. *)
PROCEDURE New*(): INTEGER;
VAR o: CharOuts; i, n: INTEGER;
BEGIN
  charcount := C.Sbits(C.SetSbits(0, charcount));
  IF charcount >= LEN(charout^) THEN
    NEW(o, LEN(charout^) + 32);
    FOR i := 0 TO SHORT(LEN(charout^)) - 1 DO o[i] := charout[i] END;
    charout := o
  END;
  charout[charcount].op := NIL; charout[charcount].width := 0;
  charout[charcount].height := 0; charout[charcount].depth := 0;
  charout[charcount].ch := 0;
  n := charcount;
  IF n >= count THEN count := n + 1 END;
  INC(charcount);
  RETURN n
END New;

(* charout[i].ch, or 0 for an entry never made *)
PROCEDURE CharOf(i: INTEGER): Tchar;
BEGIN
  IF (i >= 0) & (i < count) THEN RETURN charout[i].ch END;
  RETURN 0
END CharOf;

(* the entry a CHAR names, or -1 if none was made *)
PROCEDURE Index*(t: Tchar): INTEGER;
VAR i: INTEGER;
BEGIN
  i := C.Sbits(t);
  IF i < count THEN RETURN i END;
  RETURN -1
END Index;

(* t, a CHAR followed one step: charout[sbits(t)].ch *)
PROCEDURE Ch1*(t: Tchar): Tchar;
BEGIN
  IF C.IsXFunc(t, C.Char) THEN RETURN CharOf(C.Sbits(t)) END;
  RETURN t
END Ch1;

(* t, a CHAR followed to the character it stands for:
   while (isxfunc(t, CHAR)) t = charout[sbits(t)].ch *)
PROCEDURE Ch*(t: Tchar): Tchar;
BEGIN
  WHILE C.IsXFunc(t, C.Char) DO t := CharOf(C.Sbits(t)) END;
  RETURN t
END Ch;

PROCEDURE Init*;
BEGIN
  chartab := NIL; fchartab := NIL; Grow(256);
  NEW(charout, 32); count := 0; charcount := 0;
  Ma.charOut := CharOf
END Init;

BEGIN
  Init
END TroffCharTab.
