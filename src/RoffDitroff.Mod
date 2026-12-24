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

(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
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
     D...  drawing: op "D", fn the function, v and nv its numbers
       Dl dx dy [c]  a line; c, which troff writes as ".", only if it
             is on the same line (PLAN.md, Phase 6.1, choice 3): mark
       Dc d, DC d     a circle, a filled one
       De a b, DE a b an ellipse, a filled one
       Da dx1 dy1 dx2 dy2, DA ...  an arc, counter-clockwise, clockwise
       Dp dx dy ..., DP ..., D~ ..., Dq ...  a path, a filled polygon,
             a spline, one without its ends: pairs, to the first that
             isn't a number
       Dt w n         the line's thickness (dpost moves right by w)
       DF ..., Df ... colors, ignored: the rest of the line, in name
     x...  device control: op "x", name its word, sub the word's first
           letter, which is all dpost looks at (devcntrl):
       x init, x trailer, x pause, x stop   sub i, t, p, s
       x T name       the device: arg, kept to 19 bytes, as devname
       x res n ...    the resolution: n; the rest of the line is skipped
       x font n name [file [flag]]  mount a font: n, arg, file, flag (0
             if it isn't there)
       x Height n, x Slant n  n; x H FractSize f, f
       x X name[:] text, with lines after it that begin with "+": arg the
             name, text the rest of the line, its newline with it, and
             of each "+" line, less the "+"
       x X InlinePicture file size, then size bytes: the picture, in
             data[0 .. ndata-1], and file its name
     Any other x is skipped, as dpost skips it. x's word, and the names
     after x T, x font and x X, must be on x's line, as grops has them,
     or there is an Error (PLAN.md, Phase 6.1, chunk 3, choice 3).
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
  NoChar* = 5;  (* "character expected": nnc, c or D at the end *)
  BadDraw* = 6;  (* "unknown drawing function %c" *)
  BadPicture* = 7;  (* "in-line picture error": no file and size *)
  ShortPicture* = 8;  (* "error copying in-line picture file": the input
    ends in the picture *)
  MissingArg* = 9;  (* "missing argument": an x name not on x's line *)

  FractSize* = -23;  (* s FractSize f: the size is f, fractional *)
  NameSize = 4096;  (* conv's str[], sget's bound for C and f *)
  DevSize = 20;  (* devcntrl's devname[], sget's bound for x T *)

TYPE
  Numbers* = POINTER TO ARRAY OF INTEGER;

  Command* = RECORD
    op-: CHAR;  (* the command's letter, or End or Error *)
    line-: LONGINT;  (* the line the command begins on *)
    move-: BOOLEAN;  (* c: nnc, a move right n before c *)
    ch-: CHAR;  (* c's character *)
    n-: INTEGER;  (* the number: N s f H h V v p, nnc's nn *)
    f-: REAL;  (* s FractSize's size *)
    name-: S.String;  (* C's and f's word; DF's and Df's line *)
    fn-: CHAR;  (* D's drawing function *)
    v-: Numbers;  (* D's numbers, v[0 .. nv-1]; a list's in x, y pairs *)
    nv-: LONGINT;
    mark-: CHAR;  (* Dl's third argument, 0X if there is none *)
    sub-: CHAR;  (* x's letter, the first of its word in name, or 0X *)
    arg-: S.String;  (* x T's device, x font's name, x X's name *)
    text-: S.String;  (* x X's text *)
    file-: S.String;  (* x font's file, InlinePicture's file *)
    flag-: INTEGER;  (* x font's flag *)
    data-: S.String;  (* InlinePicture's bytes, data[0 .. ndata-1] *)
    ndata-: LONGINT;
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

(* Count numbers after D, in c.v[c.nv ..], or an Error *)
PROCEDURE Ints(d: Reader; VAR c: Command; count: INTEGER);
BEGIN
  WHILE (count > 0) & (c.op = "D") DO
    IF Scan.Int(d.s, c.v[c.nv]) THEN INC(c.nv)
    ELSE Fail(c, NoInt, "integer argument expected")
    END;
    DEC(count)
  END
END Ints;

(* x, y pairs after D, in c.v, to the first pair that doesn't begin with
   a number; a pair with no y is an Error, where dpost drops its x *)
PROCEDURE Pairs(d: Reader; VAR c: Command);
  VAR x: INTEGER; w: Numbers; i: LONGINT;
BEGIN
  WHILE (c.op = "D") & Scan.Int(d.s, x) DO
    IF c.nv + 2 > LEN(c.v^) THEN
      NEW(w, 2 * LEN(c.v^));
      FOR i := 0 TO c.nv - 1 DO w[i] := c.v[i] END;
      c.v := w
    END;
    c.v[c.nv] := x; INC(c.nv);
    Ints(d, c, 1)
  END
END Pairs;

(* Dl's third argument, from the bytes after dy up to the newline: the
   C's " %c" would read on past the newline, and take the first letter
   of the next command *)
PROCEDURE Mark(d: Reader; VAR c: Command);
  VAR b: INTEGER;
BEGIN
  REPEAT b := Scan.Get(d.s) UNTIL ~Scan.IsSpace(b) OR (b = 0AH);
  IF (b = 0AH) OR (b = Scan.Eof) THEN Scan.Unget(d.s, b)
  ELSE c.mark := CHR(b)
  END
END Mark;

(* What follows D *)
PROCEDURE Draw(d: Reader; VAR c: Command);
  CONST Text = "unknown drawing function ";
  VAR b: INTEGER; len: LONGINT; m: ARRAY 30 OF CHAR; got: BOOLEAN;
BEGIN
  b := Scan.Get(d.s);
  IF b = Scan.Eof THEN Fail(c, NoChar, "character expected"); RETURN END;
  c.fn := CHR(b); NEW(c.v, 8); c.nv := 0;
  CASE c.fn OF
  | "l": Ints(d, c, 2); IF c.op = "D" THEN Mark(d, c) END
  | "c", "C": Ints(d, c, 1)
  | "e", "E", "t": Ints(d, c, 2)
  | "a", "A": Ints(d, c, 4)
  | "p", "P", "~", "q": Pairs(d, c)
  | "F", "f": got := Scan.Line(d.s, c.name, len)  (* "" at the end *)
  ELSE
    m := Text; len := 0; WHILE m[len] # 0X DO INC(len) END;
    m[len] := c.fn; m[len + 1] := 0X;
    Fail(c, BadDraw, m)
  END
END Draw;

(* s, in a string twice as long, of which s[0 .. n-1] are kept *)
PROCEDURE Grow(s: S.String; n: LONGINT): S.String;
  VAR t: S.String; i: LONGINT;
BEGIN
  NEW(t, 2 * LEN(s^));
  FOR i := 0 TO n - 1 DO t[i] := s[i] END;
  RETURN t
END Grow;

(* sscanf's %s in t from i: blanks, then the bytes to the next blank or
   the end; "" if there are none. i is left after them. *)
PROCEDURE ScanWord(t: S.String; VAR i: LONGINT): S.String;
  VAR start: LONGINT;
BEGIN
  WHILE S.IsSpace(t[i]) DO INC(i) END;
  start := i;
  WHILE (t[i] # 0X) & ~S.IsSpace(t[i]) DO INC(i) END;
  RETURN S.Sub(t^, start, i - start)
END ScanWord;

(* sscanf's %ld in t from i, in v, kept to MAX(LONGINT) and MIN(LONGINT)
   as strtol keeps it; FALSE if there are no digits *)
PROCEDURE ScanLong(t: S.String; VAR i: LONGINT; VAR v: LONGINT): BOOLEAN;
  VAR neg: BOOLEAN; d: LONGINT;
BEGIN
  WHILE S.IsSpace(t[i]) DO INC(i) END;
  neg := t[i] = "-";
  IF (t[i] = "-") OR (t[i] = "+") THEN INC(i) END;
  IF (t[i] < "0") OR (t[i] > "9") THEN RETURN FALSE END;
  v := 0;
  WHILE (t[i] >= "0") & (t[i] <= "9") DO
    d := ORD(t[i]) - ORD("0");
    (* v is kept negative, so MIN(LONGINT) fits *)
    IF v < (MIN(LONGINT) + d) DIV 10 THEN v := MIN(LONGINT) ELSE v := v * 10 - d END;
    INC(i)
  END;
  IF ~neg THEN
    IF v = MIN(LONGINT) THEN v := MAX(LONGINT) ELSE v := -v END
  END;
  RETURN TRUE
END ScanLong;

(* InlinePicture's file and size, from c.text, then the picture: size
   bytes, from the byte after the x line's newline. dpost reads and drops
   that byte first, which it once had to, when it read the line without
   its newline (PLAN.md, Phase 6.1, chunk 3), and so reads one byte past
   each picture; poroff doesn't. Where the input ends in a picture, dpost
   copies EOF as byte 255 to the size; poroff gives an Error. *)
PROCEDURE Picture(d: Reader; VAR c: Command);
  VAR i, size, k: LONGINT; b: INTEGER;
BEGIN
  i := 0; c.file := ScanWord(c.text, i);
  IF (c.file[0] = 0X) OR ~ScanLong(c.text, i, size) THEN
    Fail(c, BadPicture, "in-line picture error"); RETURN
  END;
  IF size < 0 THEN size := 0 END;
  c.ndata := 0; NEW(c.data, 64);
  WHILE c.ndata < size DO
    b := Scan.Get(d.s);
    IF b = Scan.Eof THEN
      Fail(c, ShortPicture, "error copying in-line picture file"); RETURN
    END;
    IF c.ndata + 1 >= LEN(c.data^) THEN
      c.data := Grow(c.data, c.ndata)
    END;
    c.data[c.ndata] := CHR(b); INC(c.ndata)
  END;
  c.data[c.ndata] := 0X
END Picture;

(* Whether a name follows on x's line: blanks other than a newline are
   skipped, and a newline or the end gives an Error, left unread, as in
   grops; dpost reads the next line's first word (PLAN.md, Phase 6.1,
   chunk 3, choice 3) *)
PROCEDURE OnLine(d: Reader; VAR c: Command): BOOLEAN;
  VAR b: INTEGER;
BEGIN
  REPEAT b := Scan.Get(d.s) UNTIL ~Scan.IsSpace(b) OR (b = 0AH);
  Scan.Unget(d.s, b);
  IF (b = 0AH) OR (b = Scan.Eof) THEN
    Fail(c, MissingArg, "missing argument"); RETURN FALSE
  END;
  RETURN TRUE
END OnLine;

(* x X: the name, up to a blank or ":", which is dropped, then the rest
   of the line, and each line after it that begins with "+", less the
   "+". dpost reads a line in pieces of 4096 bytes, and the second piece
   on as commands; poroff reads it whole, as grops does. *)
PROCEDURE Special(d: Reader; VAR c: Command);
  VAR b: INTEGER; name, more: S.String; n, len: LONGINT; got: BOOLEAN;
BEGIN
  IF ~OnLine(d, c) THEN RETURN END;
  b := Scan.Get(d.s);
  NEW(name, 64); n := 0; name[0] := 0X;
  WHILE (b # Scan.Eof) & ~Scan.IsSpace(b) & (b # ORD(":")) DO
    IF n + 1 < NameSize THEN
      IF n + 1 >= LEN(name^) THEN name := Grow(name, n) END;
      name[n] := CHR(b); INC(n); name[n] := 0X
    END;
    b := Scan.Get(d.s)
  END;
  IF b # ORD(":") THEN Scan.Unget(d.s, b) END;
  c.arg := name;
  got := Scan.Line(d.s, c.text, len);  (* "" at the end, where dpost
    reads a buffer it never filled: "x X :" *)
  LOOP
    b := Scan.Get(d.s);
    IF b # ORD("+") THEN Scan.Unget(d.s, b); EXIT END;
    got := Scan.Line(d.s, more, n);
    c.text := S.Concat(c.text^, more^)
  END;
  IF S.Equal(c.arg^, "InlinePicture") THEN Picture(d, c) END
END Special;

(* What follows x *)
PROCEDURE Control(d: Reader; VAR c: Command);
  VAR len, i: LONGINT; got: BOOLEAN;
BEGIN
  IF ~OnLine(d, c) THEN RETURN END;
  Scan.Word(d.s, NameSize, c.name); c.sub := c.name[0];
  CASE c.sub OF
  | "T": IF OnLine(d, c) THEN Scan.Word(d.s, DevSize, c.arg) END
  | "r", "S": Int(d, c)
  | "f":
    Int(d, c);
    IF (c.op = "x") & OnLine(d, c) THEN
      Scan.Word(d.s, NameSize, c.arg);
      (* the rest of the line, which dpost reads with fgets, where the C
         reads a buffer it never filled at the end *)
      got := Scan.Line(d.s, c.text, len);
      (* sscanf's "%s %d": no number leaves the flag 0 *)
      i := 0; c.file := ScanWord(c.text, i); c.flag := S.Strtol(c.text^, i);
      c.text := NIL;
      RETURN
    END
  | "H":
    Int(d, c);
    IF (c.op = "x") & (c.n = FractSize) & ~Scan.Real(d.s, c.f) THEN
      Fail(c, NoReal, "real argument expected")
    END
  | "X": Special(d, c); RETURN
  ELSE
  END;
  IF c.op = "x" THEN Scan.SkipLine(d.s) END
END Control;

(* The next command in c; End at the end, and at every call after it *)
PROCEDURE Next*(d: Reader; VAR c: Command);
  VAR b, b2: INTEGER;
BEGIN
  c.move := FALSE; c.ch := 0X; c.n := 0; c.f := 0; c.name := NIL;
  c.error := 0; c.msg := NIL; c.fn := 0X; c.v := NIL; c.nv := 0;
  c.mark := 0X; c.sub := 0X; c.arg := NIL; c.text := NIL; c.file := NIL;
  c.flag := 0; c.data := NIL; c.ndata := 0;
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
  | "D": Draw(d, c)
  | "x": Control(d, c)
  ELSE BadByte(c, b)
  END
END Next;

END RoffDitroff.
