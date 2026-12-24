MODULE TroffDraw;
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
(*	from OpenSolaris "t6.c	1.9	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)t6.c	1.194 (gritter) 2/7/10
 *)
(*
 * Changes Copyright (c) 2014 Carsten Kunze <carsten.kunze at arcor.de>
 *)
(*
 * Portions Copyright (c) 2017 Roy Fisher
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
(* TroffDraw: drawing. From n9.c: connectchar, setline (\l), setov
   (\o), setbra (\b), setvline (\L) and setdraw (\D). CDDL, as they
   are.

   Each reads its escape's argument and pushes back what draws it:
   characters and motions, which the line is built of as any others.
   \D's are a drawing function, DRAWFCN, its type, its character,
   its arguments as motions and DRAWFCN again, each with no width but
   the motions; ptout0 (TroffOut) writes it as a D command. nroff's
   setdraw, which writes \l and \L instead, is Phase 9's.

   Fixed here (decision 11): \o's buffer is one longer, for the 0 the
   C writes past it after NOV characters; \D's ellipse with no
   argument has its two motions 0, where the C left them unset.
   TroffOut reads an argument not given as 0, where the C reads past
   the drawing. \l of a character of no width draws nothing and says
   so, where the C divides by 0 and dies (the user's choice,
   2026-12-10, #1b; PLAN.md, Phase 7.7, chunk 4). *)

IMPORT C := TroffChars, Dev := TroffDev, I := TroffInput, N := TroffNum, E := TroffEnv,
  Es := TroffEscapes, Msg := TroffMsg,
  FT := TroffFontTab;

CONST
  NC = 1024;  (* the C's buffers, of NC tchars *)
  NOV = 10;  (* NOV: \o's characters *)
  NPair = NC DIV 2 - 6;  (* NPAIR: \D's pairs *)
  Nl = 10;

TYPE
  Tchar = C.Tchar;

(* C's /, toward 0 *)
PROCEDURE CDiv(a, b: INTEGER): INTEGER;
BEGIN
  IF (a >= 0) = (b > 0) THEN RETURN ABS(a) DIV ABS(b)
  ELSE RETURN -(ABS(a) DIV ABS(b))
  END
END CDiv;

(* C's %, with the sign of a *)
PROCEDURE CMod(a, b: INTEGER): INTEGER;
BEGIN
  RETURN a - CDiv(a, b) * b
END CMod;

(* c with chbits, the environment's font and size *)
PROCEDURE WithChbits(c: INTEGER): Tchar;
BEGIN
  RETURN C.SetCbits(E.env.chbits, c)
END WithChbits;

(* connectchar: \l's character i is one that joins: .connectchar's, or
   by default \(ru, \(ul and \(rn *)
PROCEDURE ConnectChar(i: Tchar): BOOLEAN;
VAR c, k: INTEGER;
BEGIN
  c := C.Cbits(i);
  IF E.env.connectch[0] # 0 THEN
    k := 0;
    WHILE E.env.connectch[k] # 0 DO
      IF c = E.env.connectch[k] THEN RETURN TRUE END;
      INC(k)
    END;
    RETURN FALSE
  END;
  RETURN (c = FT.cRule) OR (c = FT.cUnder) OR (c = FT.cRooten)
END ConnectChar;

(* setline: \l'Nc', a horizontal line of N, of c repeated (\(ru by
   default); a part of c, joined, makes up what is left over *)
PROCEDURE SetLine;
VAR buf: ARRAY 8 OF Tchar; n: INTEGER; c, delim: Tchar;
  length, w, cnt, rem, temp: INTEGER;
BEGIN
  c := I.Getch();
  IF C.IsMot(c) THEN RETURN END;
  delim := c;
  N.vflag := 0;
  N.dfact := N.em();
  length := N.Quant(N.Hatoi(), N.hor);
  N.dfact := 1;
  IF length = 0 THEN c := Es.Eat(delim); RETURN END;
  LOOP
    c := I.Getch();
    IF Es.IsSame(c, delim) THEN
      I.ch := c;
      c := WithChbits(FT.cRule);
      EXIT
    ELSIF C.Cbits(c) # C.Filler THEN EXIT
    END
  END;
  w := Dev.dev.Width(c);
  IF w = 0 THEN
    (* the C divides by 0 and dies; groff draws nothing, silently;
       poroff draws nothing and says so (decision of 2026-12-10,
       Phase 7.7, chunk 4, #1b) *)
    Msg.Error("cannot draw a line of a zero-width character");
    c := Es.Eat(delim); RETURN
  END;
  n := 0;
  IF length < 0 THEN
    buf[n] := Es.Makem(length); INC(n);
    length := -length
  END;
  cnt := CDiv(length, w);
  IF cnt = 0 THEN
    temp := CDiv(w - length, 2);
    buf[n] := Es.Makem(-temp); INC(n);
    buf[n] := c; INC(n);
    buf[n] := Es.Makem(-(w - length - temp)); INC(n)
  ELSE
    rem := CMod(length, w);
    IF rem # 0 THEN
      IF ConnectChar(c) THEN buf[n] := C.With(c, C.ZBit); INC(n) END;
      buf[n] := Es.Makem(rem); INC(n)
    END;
    buf[n] := C.Rpt; INC(n);
    buf[n] := cnt; INC(n);
    buf[n] := c; INC(n)
  END;
  c := Es.Eat(delim);
  I.Pushback(buf, n)
END SetLine;

(* setov: \o'abc', the characters overstruck, each centred on the
   widest *)
PROCEDURE SetOv;
VAR o: ARRAY NOV + 1 OF Tchar; w: ARRAY NOV + 1 OF INTEGER;
  i, delim: Tchar; j, k, t: INTEGER; swapped: BOOLEAN;
BEGIN
  i := I.Getch();
  IF C.IsMot(i) THEN RETURN END;
  delim := i;
  j := 0; k := 0;
  LOOP
    IF k >= NOV THEN EXIT END;
    i := I.Getch(); j := C.Cbits(i);
    IF Es.IsSame(i, delim) OR (j = Nl) THEN EXIT END;
    o[k] := i; w[k] := Dev.dev.Width(i);
    INC(k)
  END;
  (* the C's issame(j, delim): the code of the last read, alone *)
  IF ~Es.IsSame(j, delim) THEN Es.NoDelim(delim) END;
  o[k] := 0; w[k] := 0;
  IF o[0] = 0 THEN RETURN END;
  (* widest first *)
  REPEAT
    swapped := FALSE;
    k := 1;
    WHILE o[k] # 0 DO
      IF w[k-1] < w[k] THEN
        swapped := TRUE;
        t := w[k]; w[k] := w[k-1]; w[k-1] := t;
        i := o[k]; o[k] := o[k-1]; o[k-1] := i
      END;
      INC(k)
    END
  UNTIL ~swapped;
  I.Unget(Es.Makem(CDiv(w[0], 2)));
  k := 0;
  WHILE o[k] # 0 DO INC(k) END;
  WHILE k > 0 DO
    DEC(k);
    I.Unget(Es.Makem(-CDiv(w[k] + w[k+1], 2)));
    I.Unget(o[k])
  END
END SetOv;

(* setbra: \b'abc', the characters stacked, an em apart, centred on
   the line *)
PROCEDURE SetBra;
VAR buf: ARRAY NC OF Tchar; i, delim, dwn: Tchar; j, k, cnt, end, v: INTEGER;
BEGIN
  i := I.Getch();
  IF C.IsMot(i) THEN RETURN END;
  delim := i;
  j := 1;
  cnt := 0;
  IF Dev.dev.terminal THEN v := 2 * Es.halfline ELSE v := N.em() END;
  dwn := C.With(C.With(Es.SAbsMot(v), C.Mot), C.VMot);
  LOOP
    i := I.Getch(); k := C.Cbits(i);
    IF Es.IsSame(delim, i) OR (k = Nl) OR (j > NC - 4) THEN EXIT END;
    buf[j] := C.With(i, C.ZBit); INC(j);
    buf[j] := dwn; INC(j);
    INC(cnt)
  END;
  IF ~Es.IsSame(i, delim) THEN Es.NoDelim(delim) END;
  DEC(cnt);
  IF cnt < 0 THEN RETURN
  ELSIF cnt = 0 THEN
    (* one character: it alone, with no width, as the C does *)
    I.ch := buf[j - 2];
    RETURN
  END;
  end := j;
  DEC(j);
  IF Dev.dev.terminal THEN v := cnt * Es.halfline
  ELSE v := SHORT(LONG(cnt) * N.em() DIV 2)
  END;
  buf[j] := C.With(C.With(C.With(Es.SAbsMot(v),
    C.Mot), C.NMot), C.VMot);
  buf[0] := buf[j];
  DEC(j);
  buf[j] := C.Without(buf[j], C.ZBit);
  I.Pushback(buf, end)
END SetBra;

(* setvline: \L'Nc', a vertical line of N, of c (\(br by default)
   repeated an em apart, drawn down, or up for N negative *)
PROCEDURE SetVline;
VAR buf: ARRAY NC OF Tchar; c, d, delim, rem, ver: Tchar;
  i, cnt, v, n: INTEGER; neg: BOOLEAN;
BEGIN
  c := I.Getch();
  IF C.IsMot(c) THEN RETURN END;
  delim := c;
  N.dfact := E.env.lss;
  INC(N.vflag);
  i := N.Quant(N.Hatoi(), N.vert);
  N.dfact := 1;
  IF i = 0 THEN
    c := Es.Eat(delim);
    N.vflag := 0;
    RETURN
  END;
  c := I.Getch();
  IF Es.IsSame(c, delim) THEN
    c := WithChbits(FT.cBoxrule)
  ELSE
    d := I.Getch();
    IF ~Es.IsSame(d, delim) THEN Es.NoDelim(delim) END
  END;
  c := C.With(c, C.ZBit);
  neg := i < 0;
  IF neg THEN i := -i END;
  IF Dev.dev.terminal THEN v := 2 * Es.halfline ELSE v := N.em() END;
  cnt := i DIV v;
  rem := Es.Makem(i MOD v);
  ver := Es.Makem(v);
  IF neg THEN rem := C.With(rem, C.NMot); ver := C.With(ver, C.NMot) END;
  n := 0;
  IF ~neg THEN buf[n] := ver; INC(n) END;
  IF C.AbsMot(rem) # 0 THEN
    buf[n] := c; INC(n);
    buf[n] := rem; INC(n)
  END;
  WHILE (n < NC - 3) & (cnt > 0) DO
    DEC(cnt);
    buf[n] := c; INC(n);
    buf[n] := ver; INC(n)
  END;
  buf[n - 2] := C.Without(buf[n - 2], C.ZBit);
  IF ~neg THEN DEC(n) END;
  I.Pushback(buf, n);
  N.vflag := 0
END SetVline;

(* A motion of n, horizontal or vertical *)
PROCEDURE Motion(n: INTEGER; vert: BOOLEAN): Tchar;
VAR t: Tchar;
BEGIN
  IF n >= 0 THEN t := C.With(Es.SAbsMot(n), C.Mot)
  ELSE t := C.With(C.With(Es.SAbsMot(-LONG(n)), C.Mot), C.NMot)
  END;
  IF vert THEN t := C.With(t, C.VMot) END;
  RETURN t
END Motion;

(* A motion back by n: the C's (n < 0) ? sabsmot(-n) : NMOT|sabsmot(n) *)
PROCEDURE Back(n: INTEGER; vert: BOOLEAN): Tchar;
VAR t: Tchar;
BEGIN
  IF n < 0 THEN t := C.With(Es.SAbsMot(-LONG(n)), C.Mot)
  ELSE t := C.With(C.With(Es.SAbsMot(n), C.Mot), C.NMot)
  END;
  IF vert THEN t := C.With(t, C.VMot) END;
  RETURN t
END Back;

(* s with n's decimal and then t added at s's end *)
PROCEDURE AddInt(VAR s: ARRAY OF CHAR; n: INTEGER; t-: ARRAY OF CHAR);
VAR d: ARRAY 12 OF CHAR; i, j, k: INTEGER; m: LONGINT;
BEGIN
  j := 0; WHILE s[j] # 0X DO INC(j) END;
  IF n < 0 THEN s[j] := "-"; INC(j) END;
  m := ABS(LONG(n)); i := 0;
  REPEAT d[i] := CHR(ORD("0") + m MOD 10); m := m DIV 10; INC(i) UNTIL m = 0;
  WHILE i > 0 DO DEC(i); s[j] := d[i]; INC(j) END;
  k := 0;
  WHILE t[k] # 0X DO s[j] := t[k]; INC(j); INC(k) END;
  s[j] := 0X
END AddInt;

(* nroff's \D: only a line across or down, as \l or \L (back first
   for a line leftward, read after it, as the C pushes it back), of
   "-" and "|" on lp, the box-drawing lines in UTF-8, else the default
   characters; the others draw nothing *)
PROCEDURE TerminalDraw(type, dx, dy: INTEGER);
VAR s: ARRAY 64 OF CHAR;
BEGIN
  IF type # ORD("l") THEN RETURN END;
  IF (dx # 0) & (dy = 0) THEN
    IF dx < 0 THEN
      s := "\h'"; AddInt(s, dx, "u'"); I.CPushback(s)
    END;
    s := "\l'";
    IF Dev.dev.lp THEN AddInt(s, dx, "u\&-'")
    ELSIF Dev.dev.utf8 THEN AddInt(s, dx, "u\U'2500''")
    ELSE AddInt(s, dx, "u'")
    END;
    I.CPushback(s)
  ELSIF (dy # 0) & (dx = 0) THEN
    s := "\L'";
    IF Dev.dev.lp THEN AddInt(s, dy, "u|'")
    ELSIF Dev.dev.utf8 THEN AddInt(s, dy, "u\U'2502''")
    ELSE AddInt(s, dy, "u'")
    END;
    I.CPushback(s)
  END
END TerminalDraw;

(* setdraw: \D'f dx dy ...', the drawing function f with its pairs of
   arguments: motions from the point before, but for a circle's or an
   ellipse's diameters and an arc's centre *)
PROCEDURE SetDraw;
VAR dx, dy: ARRAY NPair OF INTEGER; buf: ARRAY NC OF Tchar;
  i, j, k, type, hpos, vpos: INTEGER; c, delim: Tchar;

  (* the next character not a space; FALSE at the delimiter *)
  PROCEDURE Next(): BOOLEAN;
  BEGIN
    REPEAT
      c := I.Getch();
      IF Es.IsSame(c, delim) THEN RETURN FALSE END
    UNTIL C.Cbits(c) # ORD(" ");
    I.ch := c;
    RETURN TRUE
  END Next;

  PROCEDURE Clamp(VAR x: INTEGER);
  BEGIN
    IF x > C.MaxMot THEN x := C.MaxMot
    ELSIF x < -C.MaxMot THEN x := -C.MaxMot
    END
  END Clamp;

BEGIN
  c := I.Getch();
  IF C.IsMot(c) THEN RETURN END;
  delim := c;
  type := C.Cbits(I.Getch());
  i := 0;
  dx[0] := 0; dy[0] := 0;  (* \D'l' with none: unset in the C *)
  LOOP
    IF i >= NPair THEN EXIT END;
    IF ~Next() THEN EXIT END;
    N.vflag := 0;
    IF type = ORD(C.DrawThickness) THEN N.dfact := 1 ELSE N.dfact := N.em() END;
    dx[i] := N.Quant(N.Hatoi(), N.hor);
    Clamp(dx[i]);
    IF ~Next() THEN dy[i] := 0; INC(i); EXIT END;
    N.vflag := 1;
    N.dfact := E.env.lss;
    dy[i] := N.Quant(N.Hatoi(), N.vert);
    IF type = ORD(C.DrawThickness) THEN dy[i] := 0 ELSE Clamp(dy[i]) END;
    INC(i)
  END;
  N.dfact := 1;
  N.vflag := 0;
  IF Dev.dev.terminal THEN TerminalDraw(type, dx[0], dy[0]); RETURN END;
  buf[0] := C.With(WithChbits(C.DrawFcn), C.ZBit);
  buf[1] := C.With(WithChbits(type), C.ZBit);
  buf[2] := C.With(WithChbits(ORD(".")), C.ZBit);  (* "use default drawing
    character" *)
  hpos := 0; vpos := 0;
  j := 3;
  FOR k := 0 TO i - 1 DO
    buf[j] := Motion(dx[k], FALSE); INC(j);
    buf[j] := Motion(dy[k], TRUE); INC(j);
    INC(hpos, dx[k]);
    INC(vpos, dy[k])
  END;
  IF (type = ORD(C.DrawEllipse)) OR (type = ORD(C.DrawEllipseFi)) THEN
    IF i = 0 THEN buf[3] := Motion(0, FALSE); buf[4] := Motion(0, TRUE) END;
    buf[5] := C.With(buf[4], C.NMot);  (* "so the net vertical is zero" *)
    j := 6
  END;
  IF (I.gflag # 0)
      & ((type = ORD(C.DrawPolygon)) OR (type = ORD(C.DrawPolygonFi)))
      & ((hpos # 0) OR (vpos # 0)) THEN
    (* groff's polygons are closed: back by hpos and vpos, a motion of 0
       negative, as the C makes it *)
    buf[j] := Back(hpos, FALSE); INC(j);
    buf[j] := Back(vpos, TRUE); INC(j)
  END;
  buf[j] := C.With(WithChbits(C.DrawFcn), C.ZBit); INC(j);  (* "marks end
    for ptout" *)
  I.Pushback(buf, j)
END SetDraw;

PROCEDURE Init*;
BEGIN
  Es.setline := SetLine; Es.setvline := SetVline; Es.setdraw := SetDraw;
  Es.setbra := SetBra; Es.setov := SetOv
END Init;

END TroffDraw.
