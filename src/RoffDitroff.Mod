MODULE RoffDitroff;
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
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "dpost.c	1.11	05/06/08 SMI"	 SVr4.0 1.2		*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)dpost.c	1.176 (gritter) 8/19/08
 *)

(* RoffDitroff: reading troff's device-independent output, ditroff, a
   command at a time. From heirloom-doctools'
   troff/troff.d/dpost.d/dpost.c, conv and devcntrl, the reading in
   them, with what dpost does with each command left to dpost; CDDL, as
   dpost.c is.

   Next gives each command as a Command: its letter in op, and what it
   read. The C reads and acts at once, so where it stops on bad input,
   dpost has already acted on everything before it; Next gives bad input
   as an Error command in its place, and the reader can go on after it,
   as dpost does when told to ignore errors (-I).

   Where the C reads a number that isn't there, fscanf leaves its
   variable as it was, and dpost acts on whatever an earlier command put
   there. poroff gives an Error instead, as grops stops with "integer
   argument expected" (PLAN.md, Phase 6.1, choice 1). Lines are counted
   as they are, not as dpost's lineno counts them (choice 2, RoffScan).

   The commands (dpost.c's comment, and troff's ditroff(7)):
     nnc   move right nn (two digits), then print c: op "c", move TRUE
     cc    print c: op "c"
     Cxyz  print the character named xyz: op "C", name
     Nn    print the font's character n: op "N"
     sn    point size n; s-23 f, the fractional size f: op "s", n, f
     fn    font position n: op "f", name and n, as atoi reads name
     Hn hn Vn vn   absolute and relative motion: n
     pn    page n
     w     a word space
     n b a the end of a line: op "n"
     #...  a comment, skipped
   Blanks, newlines and 0 bytes between commands are skipped. *)

IMPORT RoffInput, Scan := RoffScan, S := RoffStrings;

CONST
  End* = 0X;  (* op at the end of the input *)
  Error* = 1X;  (* op of bad input: error says what, msg what dpost says *)

  (* Command.error *)
  BadChar* = 1;  (* "unknown input character %o %c" *)
  NoInt* = 2;  (* "integer argument expected": a number isn't there *)
  NoReal* = 3;  (* "real argument expected": s-23 with no size after it *)
  NoDigit* = 4;  (* "digit expected": nnc with one digit *)
  NoChar* = 5;  (* "character expected": nnc or c at the end *)

  FractSize* = -23;  (* s FractSize f: the size is f, fractional *)
  NameSize = 4096;  (* conv's str[], sget's bound for C and f *)

TYPE
  Command* = RECORD
    op-: CHAR;  (* the command's letter, or End or Error *)
    line-: LONGINT;  (* the line the command begins on *)
    move-: BOOLEAN;  (* c: nnc, a move right n before c *)
    ch-: CHAR;  (* c's character *)
    n-: INTEGER;  (* the number: N s f H h V v p, nnc's nn *)
    f-: REAL;  (* s FractSize's size *)
    name-: S.String;  (* C's and f's word *)
    error-: INTEGER;  (* an Error's kind *)
    msg-: S.String  (* an Error's message, as dpost words it *)
  END;

  Reader* = POINTER TO ReaderDesc;
  ReaderDesc* = RECORD
    s: Scan.Scanner
  END;

(* A Reader of r's ditroff *)
PROCEDURE New*(r: RoffInput.Reader): Reader;
  VAR d: Reader;
BEGIN
  NEW(d); d.s := Scan.New(r);
  RETURN d
END New;

(* The line the next command begins on, or that the input ends on *)
PROCEDURE Line*(d: Reader): LONGINT;
BEGIN
  RETURN d.s.line
END Line;

PROCEDURE Fail(VAR c: Command; kind: INTEGER; msg: ARRAY OF CHAR);
BEGIN
  c.op := Error; c.error := kind; c.msg := S.New(msg)
END Fail;

(* "unknown input character %o %c", for the byte b *)
PROCEDURE BadByte(VAR c: Command; b: INTEGER);
  CONST Text = "unknown input character ";
  VAR m: ARRAY 40 OF CHAR; i: LONGINT;
BEGIN
  m := Text; i := 0; WHILE m[i] # 0X DO INC(i) END;
  IF b >= 64 THEN m[i] := CHR(ORD("0") + b DIV 64); INC(i) END;
  IF b >= 8 THEN m[i] := CHR(ORD("0") + b DIV 8 MOD 8); INC(i) END;
  m[i] := CHR(ORD("0") + b MOD 8); m[i + 1] := " "; m[i + 2] := CHR(b);
  m[i + 3] := 0X;
  Fail(c, BadChar, m)
END BadByte;

(* A number after the command, in c.n, or an Error *)
PROCEDURE Int(d: Reader; VAR c: Command);
BEGIN
  IF ~Scan.Int(d.s, c.n) THEN
    Fail(c, NoInt, "integer argument expected")
  END
END Int;

(* The next command in c; End at the end, and at every call after it *)
PROCEDURE Next*(d: Reader; VAR c: Command);
  VAR b, b2: INTEGER;
BEGIN
  c.move := FALSE; c.ch := 0X; c.n := 0; c.f := 0; c.name := NIL;
  c.error := 0; c.msg := NIL;
  LOOP
    REPEAT b := Scan.Get(d.s)
    UNTIL (b # 0AH) & (b # ORD(" ")) & (b # 0);
    IF b # ORD("#") THEN EXIT END;
    Scan.SkipLine(d.s)
  END;
  (* a newline read as nnc's or c's character is counted, as RoffScan
     counts every newline, but the command began before it *)
  c.line := d.s.line;
  IF b = Scan.Eof THEN c.op := End; RETURN END;
  c.op := CHR(b);
  CASE c.op OF
  | "0" .. "9":
    b2 := Scan.Get(d.s);
    IF (b2 < ORD("0")) OR (b2 > ORD("9")) THEN
      Scan.Unget(d.s, b2); Fail(c, NoDigit, "digit expected"); RETURN
    END;
    c.n := (b - ORD("0")) * 10 + b2 - ORD("0"); c.move := TRUE;
    c.op := "c";
    b := Scan.Get(d.s);
    IF b = Scan.Eof THEN Fail(c, NoChar, "character expected")
    ELSE c.ch := CHR(b)
    END
  | "c":
    b := Scan.Get(d.s);
    IF b = Scan.Eof THEN Fail(c, NoChar, "character expected")
    ELSE c.ch := CHR(b)
    END
  | "C": Scan.Word(d.s, NameSize, c.name)
  | "N", "H", "h", "V", "v", "p": Int(d, c)
  | "s":
    Int(d, c);
    IF (c.op = "s") & (c.n = FractSize) & ~Scan.Real(d.s, c.f) THEN
      Fail(c, NoReal, "real argument expected")
    END
  | "f":
    Scan.Word(d.s, NameSize, c.name); c.n := S.Atoi(c.name^, 0)
  | "w":
  | "n": Scan.SkipLine(d.s)
  (* to come: D, drawing (Phase 6.1, chunk 2); x, device control
     (chunk 3). Until then each is skipped to the end of its line. *)
  | "D", "x": Scan.SkipLine(d.s)
  ELSE BadByte(c, b)
  END
END Next;

END RoffDitroff.
