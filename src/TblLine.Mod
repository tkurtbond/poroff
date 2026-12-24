MODULE TblLine;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* TblLine: the troff that draws a table's horizontal rules, single or
   double, across one row or part of it, with the corners and crossings
   of box-drawing characters on terminals.

   Ported from heirloom-doctools' tbl, at 2e9b0c6: tu.c (udbdc,
   makeline, fullwide, drawline, glibe, grbe), tt.c (tohcol), under its
   licence, the Regents of the University of California's
   (LICENSE.d/BERKELEY.LICENSE). Its header:

	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T
	  All Rights Reserved

	Copyright (c) 1980 Regents of the University of California.
	All rights reserved. The Berkeley software License Agreement
	specifies the terms and conditions for redistribution.

	Copyright (c) 1983, 1984 1985, 1986, 1987, 1988, Sun Microsystems, Inc.
	All Rights Reserved.

	from OpenSolaris "tu.c	1.5	05/06/02 SMI"	 SVr4.0 1.1

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

   What the C does, which this keeps:
   - The box-drawing characters are named as troff's \U'XXXX', in the
     C's spelling, two of them with lower-case hex digits; heirloom
     troff reads either case (decision of 2026-11-23, to keep it).
   - A double rule (= or doublebox) is two rules a point apart, which
     nroff can't separate, so on terminals it looks like one; -Tlp and
     -Tlocale draw it with = or the double box characters instead
     (decision of 2026-11-23, to keep it).

   Bugs in the C that poroff fixes (docs/user/differences.md):
   - makeline reads the first byte of an entry to see whether it is a
     short rule (\_ or \=) even when the entry is a text block, whose
     "string" is a small number taken as an address. Here a text block
     isn't a short rule. *)

IMPORT RoffOut, S := RoffStrings, In := TblInput, T := TblTable, Tr := TblTroff;

VAR
  udbdc: ARRAY 54 OF S.String;  (* [double][top][bottom][where], or NIL *)
  plus: S.String;

PROCEDURE Str(s-: ARRAY OF CHAR);
BEGIN RoffOut.String(s)
END Str;

PROCEDURE Int(n: LONGINT);
BEGIN RoffOut.Int(n)
END Int;

PROCEDURE Ln;
BEGIN RoffOut.Char(0AX)
END Ln;

(* Box: udbdc[d][tl][bl][cx] *)
PROCEDURE Box(d, tl, bl, cx: INTEGER): S.String;
BEGIN RETURN udbdc[((d * 3 + tl) * 3 + bl) * 3 + cx]
END Box;

(* tohcol: troff's move to the left edge of column ic, halfway between
   it and the column before *)
PROCEDURE Tohcol*(ic: INTEGER);
BEGIN
  IF ic = 0 THEN Str("\h'|0'")
  ELSE
    Str("\h'(|\n("); Int(ic + T.CLeft); Str("u+|\n("); Int(ic + T.CRight - 1);
    Str("u)/2u'")
  END
END Tohcol;

(* glibe: the character where a rule from cl to cr in row i meets the
   vertical line left of column c, NIL for none; on terminals *)
PROCEDURE Glibe(i, c, cl, cr, lintype: INTEGER): S.String;
  VAR s: S.String; tl, bl, cx, d: INTEGER;
BEGIN
  s := NIL;
  IF c = cl THEN cx := 0 ELSIF c = cr THEN cx := 2 ELSE cx := 1 END;
  IF lintype = ORD("=") THEN d := 1 ELSE d := 0 END;
  IF i = 0 THEN
    bl := T.Lefdata(1, c);
    IF (bl >= 1) & (bl <= 2) THEN
      IF In.tlp THEN s := plus ELSE s := Box(d, 0, bl, cx) END
    END
  ELSIF i < T.nlin - 1 THEN
    tl := T.Lefdata(i - 1, c); bl := T.Lefdata(i + 1, c);
    IF (tl >= 0) & (tl <= 2) & (bl >= 0) & (bl <= 2) THEN
      IF In.tlp THEN
        IF (tl # 0) OR (bl # 0) THEN s := plus END
      ELSE
        s := Box(d, tl, bl, cx)
      END
    END
  ELSE
    tl := T.Lefdata(i - 1, c);
    IF (tl >= 1) & (tl <= 2) THEN
      IF In.tlp THEN s := plus ELSE s := Box(d, tl, 0, cx) END
    END
  END;
  RETURN s
END Glibe;

(* grbe: the character where a rule in row i meets the box's right
   edge, NIL for none; on terminals *)
PROCEDURE Grbe(i, lintype: INTEGER): S.String;
  VAR tl, bl, d: INTEGER;
BEGIN
  IF lintype = ORD("=") THEN d := 1 ELSE d := 0 END;
  IF i = 0 THEN tl := 0 ELSIF T.dboxflg THEN tl := 2 ELSE tl := 1 END;
  IF (i # 0) & (i >= T.nlin - 1) THEN bl := 0
  ELSIF T.dboxflg THEN bl := 2 ELSE bl := 1
  END;
  IF In.utf8 THEN RETURN Box(d, tl, bl, 2)
  ELSIF (tl # 0) OR (bl # 0) THEN RETURN plus
  END;
  RETURN NIL
END Grbe;

(* ExtendLeft: how far a rule goes past the vertical line it starts at,
   for interv's answer iv, on rule ln of lcount *)
PROCEDURE ExtendLeft(iv, ln, lcount: INTEGER; VAR ex: ARRAY OF CHAR);
BEGIN
  IF lcount > 1 THEN
    IF iv = T.Top THEN
      IF ln = 0 THEN COPY("1p", ex) ELSE COPY("-1p", ex) END
    ELSIF iv = T.Bot THEN
      IF ln = 1 THEN COPY("1p", ex) ELSE COPY("-1p", ex) END
    ELSIF iv = T.Thru THEN COPY("1p", ex)
    END
  ELSIF lcount = 1 THEN
    IF (iv = T.Top) OR (iv = T.Bot) THEN COPY("-1p", ex)
    ELSIF iv = T.Thru THEN COPY("1p", ex)
    END
  END
END ExtendLeft;

PROCEDURE ExtendRight(iv, ln, lcount: INTEGER; VAR ex: ARRAY OF CHAR);
BEGIN
  IF lcount > 1 THEN
    IF iv = T.Top THEN
      IF ln = 0 THEN COPY("-1p", ex) ELSE COPY("+1p", ex) END
    ELSIF iv = T.Bot THEN
      IF ln = 1 THEN COPY("-1p", ex) ELSE COPY("+1p", ex) END
    ELSIF iv = T.Thru THEN COPY("-1p", ex)
    END
  ELSIF lcount = 1 THEN
    IF (iv = T.Top) OR (iv = T.Bot) THEN COPY("+1p", ex)
    ELSIF iv = T.Thru THEN COPY("-1p", ex)
    END
  END
END ExtendRight;

(* Corners: on terminals, the characters where the rule meets the
   vertical lines, overstruck on a line of their own *)
PROCEDURE Corners(i, cl, cr, lintype: INTEGER);
  VAR corred: BOOLEAN; c, ccr, licr: INTEGER; s: S.String;
BEGIN
  ccr := cr;
  IF ccr = cl THEN INC(ccr) END;
  corred := FALSE;
  IF (ccr = T.ncol) & (T.boxflg OR T.allflg OR T.dboxflg) THEN
    s := Grbe(i, lintype);
    IF s # NIL THEN
      Ln; Str(".sp -1"); Ln;
      corred := TRUE;
      Str("\h'|\n(TWu'"); Str(s^)
    END
  END;
  licr := ccr;
  IF licr = T.ncol THEN
    DEC(licr);
    IF ~(T.boxflg OR T.allflg OR T.dboxflg) THEN DEC(ccr) END
  END;
  FOR c := cl TO licr DO
    s := Glibe(i, c, cl, ccr, lintype);
    IF s # NIL THEN
      IF ~corred THEN Ln; Str(".sp -1"); Ln; corred := TRUE END;
      Tohcol(c);
      Str(s^)
    END
  END
END Corners;

(* drawline: a rule of type lintype ("-", "=" or ShortLine) in row i
   from column cl to cr; noheight if the row has no text to keep clear
   of; shortl for a short rule, \_ or \=, the width of its column *)
PROCEDURE DrawLine*(i, cl, cr, lintype: INTEGER; noheight, shortl: BOOLEAN);
  VAR exhr, exhl: ARRAY 4 OF CHAR; lcount, ln, linpos, oldpos: INTEGER;
    nodata: BOOLEAN;
BEGIN
  lcount := 0; exhr := ""; exhl := "";
  IF lintype = ORD("-") THEN lcount := 1
  ELSIF lintype = ORD("=") THEN
    IF In.nflm THEN lcount := 1 ELSE lcount := 2 END
  ELSIF lintype = T.ShortLine THEN lcount := 1
  END;
  IF lcount <= 0 THEN RETURN END;
  nodata := (cr - cl >= T.ncol) OR noheight OR T.Allh(i);
  IF ~In.nflm THEN
    IF ~nodata THEN Str("\v'-.5m'") END;
    IF T.graphics THEN Str("\v'\n(#Du'") END
  END;
  oldpos := 0;
  FOR ln := 0 TO lcount - 1 DO
    linpos := 2 * ln - lcount + 1;
    IF linpos # oldpos THEN Str("\v'"); Int(linpos - oldpos); Str("p'") END;
    oldpos := linpos;
    IF ~shortl THEN
      Tohcol(cl);
      (* exhl and exhr are kept from rule to rule, as in the C *)
      ExtendLeft(T.Interv(i, cl), ln, lcount, exhl);
      IF exhl[0] # 0X THEN Str("\h'"); Str(exhl); RoffOut.Char("'") END;
      ExtendRight(T.Interv(i, cr + 1), ln, lcount, exhr)
    ELSE
      Str("\h'|\n("); Int(cl + T.CLeft); Str("u'")
    END;
    IF ~T.graphics THEN Str("\s\n("); Int(T.LSize) END;
    IF T.linsize THEN Str("\v'-\n("); Int(T.LSize); Str("p/6u'") END;
    IF shortl THEN
      IF T.graphics THEN
        Str("\D'l |\n("); Int(cr + T.CRight); Str("u 0'")
      ELSE
        Str("\l'|\n("); Int(cr + T.CRight); RoffOut.Char("u");
        IF In.utf8 THEN Str("\U'2500'") ELSIF In.tlp THEN Str("\-") END;
        RoffOut.Char("'")
      END
    ELSIF T.graphics THEN
      IF cr + 1 >= T.ncol THEN
        Str("\D'l |\n(TWu"); Str(exhr); Str(" 0'")
      ELSE
        Str("\D'l (|\n("); Int(cr + T.CRight); Str("u+|\n("); Int(cr + 1 + T.CLeft);
        Str("u)/2u"); Str(exhr); Str(" 0'")
      END
    ELSE
      IF cr + 1 >= T.ncol THEN Str("\l'|\n(TWu"); Str(exhr)
      ELSE
        Str("\l'(|\n("); Int(cr + T.CRight); Str("u+|\n("); Int(cr + 1 + T.CLeft);
        Str("u)/2u"); Str(exhr)
      END;
      IF In.utf8 THEN
        IF lintype = ORD("=") THEN Str("\U'2550'") ELSE Str("\U'2500'") END
      ELSIF In.tlp THEN
        IF lintype = ORD("=") THEN Str("\&=") ELSE Str("\-") END
      ELSIF In.pr1403 THEN
        IF lintype = ORD("=") THEN Str("\&=") ELSE Str("\(ru") END
      ELSE
        Str("\(ul")
      END;
      RoffOut.Char("'")
    END;
    IF T.linsize THEN Str("\v'\n("); Int(T.LSize); Str("p/6u'") END;
    IF ~T.graphics THEN Str("\s0") END
  END;
  IF oldpos # 0 THEN Str("\v'"); Int(-oldpos); Str("p'") END;
  IF T.graphics THEN Str("\v'-\n(#Du'") END;
  IF ~nodata THEN Str("\v'+.5m'") END;
  IF ~shortl & (In.utf8 OR In.tlp) THEN Corners(i, cl, cr, lintype) END
END DrawLine;

(* makeline: the rule in row i that begins at column c, of the type
   thish finds there, to the last column of that type or its span *)
PROCEDURE MakeLine*(i, c, lintype: INTEGER);
  VAR cr, type: INTEGER; shortl: BOOLEAN; e: T.Entry;
BEGIN
  type := T.Thish(i, c);
  IF type = 0 THEN RETURN END;
  e := T.Col(i, c);
  shortl := T.Point(e) & (e.s[0] = "\");
  IF (c > 0) & ~shortl & (T.Thish(i, c - 1) = type) THEN RETURN END;
  IF ~shortl THEN
    cr := c;
    WHILE (cr < T.ncol) & ((T.Ctype(i, cr) = ORD("s")) OR (type = T.Thish(i, cr))) DO
      INC(cr)
    END
  ELSE
    cr := c + 1;
    WHILE (cr < T.ncol) & (T.Ctype(i, cr) = ORD("s")) DO INC(cr) END
  END;
  DrawLine(i, c, cr - 1, lintype, FALSE, shortl)
END MakeLine;

(* fullwide: a rule across row i, broken where a vertical span goes
   through it *)
PROCEDURE FullWide*(i, lintype: INTEGER);
  VAR cr, cl: INTEGER;
BEGIN
  IF ~In.nflm THEN
    Str(".nr "); Int(T.SVs); Str(" \n(.v"); Ln; Str(".vs \n(.vu-\n(.sp"); Ln
  END;
  cr := 0;
  WHILE cr < T.ncol DO
    cl := cr;
    WHILE (i > 0) & T.Vspand(T.Prev(i), cl, TRUE) DO INC(cl) END;
    cr := cl;
    WHILE (cr < T.ncol) & ~((i > 0) & T.Vspand(T.Prev(i), cr, TRUE)) DO INC(cr) END;
    IF cl < T.ncol THEN
      IF cr < T.ncol THEN DrawLine(i, cl, cr - 1, lintype, TRUE, FALSE)
      ELSE DrawLine(i, cl, cr, lintype, TRUE, FALSE)
      END
    END
  END;
  Ln;
  IF ~In.nflm THEN Str(".vs \n("); Int(T.SVs); RoffOut.Char("u"); Ln END
END FullWide;

PROCEDURE InitBoxes;
  (* the C's table, in its order, 0000 for NULL *)
  CONST codes = "000000000000250C252C2510255325652556251425342518251c253c252425532565255625592568255C25592568255C255F256B256200000000000025522564255525542566255725582567255B255E256A2561255425662557255A2569255D255A2569255D2560256C2563";
  VAR k, j: INTEGER; s: ARRAY 9 OF CHAR; all: ARRAY 54 * 4 + 1 OF CHAR;
BEGIN
  all := codes;
  FOR k := 0 TO 53 DO
    IF all[k * 4] = "0" THEN udbdc[k] := NIL
    ELSE
      s := "\U'....'";
      FOR j := 0 TO 3 DO s[3 + j] := all[k * 4 + j] END;
      udbdc[k] := S.New(s)
    END
  END
END InitBoxes;

BEGIN
  plus := S.New("+");
  InitBoxes
END TblLine.
