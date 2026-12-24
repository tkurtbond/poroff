MODULE GrapAttr;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* GrapAttr: grap's attributes, strings and labels: the numbers of a
   plotted list, a string's justification and size, the ranges of the
   coordinate systems, the lists of strings and their pic, sprintf,
   labels and the descriptions of lines.

   Ported from heirloom-doctools' grap/misc.c (savenum, setjust,
   setsize, range, halfrange, makepoint, makefattr, makesattr,
   makeattr, addattr, slprint, juststr, sprntf), grap/label.c (all of
   it) and grap/ticks.c's desc_str, at 2e9b0c6, under their licence,
   the Lucent Public License 1.02 (LICENSE.d/LUCENT.LICENSE). Their
   header:

	Changes by Gunnar Ritter, Freiburg i. Br., Germany, October 2005.

	Derived from Plan 9 v4 /sys/src/cmd/grap/

	Copyright (C) 2003, Lucent Technologies Inc. and others.
	All Rights Reserved.

	Distributed under the terms of the Lucent Public License Version 1.02.

	Sccsid @(#)misc.c	1.3 (gritter) 10/18/05
	Sccsid @(#)label.c	1.2 (gritter) 10/18/05
	Sccsid @(#)ticks.c	1.4 (gritter) 11/27/05

   What the C does, which this keeps:
   - A string's justification and size are gathered as its attributes
     are read and given to it when it is made (makesattr), then
     forgotten.
   - slprint writes a list of strings as an invisible box: a string
     with no size of its own takes the last given before it in the
     list (and keeps it, the list being changed), and a string with no
     justification the last given; its text is that of its size
     (sizeit) if it has one or "pointsize" was set. The C's buffers
     are kept: slprint's and sizeit's text at most 999 bytes,
     sprintf's 499.
   - A label's width, for one at the left or right, is its longest
     string's length over 15.
   - The C's halfrange widens a coordinate system's y range for a
     side at the left or right unless its x range was given, and its
     x range for one at the top or bottom unless its y range was;
     kept, so a range given for one axis keeps the other from
     widening, and "coord x" with ticks at the left widens nothing.

   What it fixes (decision 11):
   - The 201st number of a list was written past num's end, and read
     back by numlist: here the numbers past the 200th are dropped
     ("too many numbers" warned of, as in the C).
   - sprintf with six or more expressions formatted nothing into a
     buffer it then returned, unset; here it is as with five: "too
     many expressions in sprintf", and the first four used. *)

IMPORT SYSTEM, RoffOut, RoffStrings, RoffReals, RoffSprintf, GrapSym, GrapInput, GrapOut,
  GrapTables;

CONST
  MaxNum* = 200;  (* MAXNUM *)
  BufMax = 999;  (* slprint's and sizeit's buffers, less their NULs *)
  SprintfMax = 499;  (* sprntf's *)

TYPE
  Str = RoffStrings.String;

  (* a text built up, as the C's buffers are with snprintf *)
  Buf* = RECORD
    s: Str;
    n: LONGINT
  END;

VAR
  num*: ARRAY MaxNum OF LONGREAL;  (* a list's numbers *)
  nnum*: INTEGER;  (* how many *)
  just*: INTEGER;  (* the justification gathered for a string *)
  sizeop*: INTEGER;  (* its size's operator, 0 if none *)
  sizexpr*: LONGREAL;  (* and size *)
  textht: LONGREAL;  (* 6 lines to the inch *)
  textwid: LONGREAL;
  labUp*, labRt*: LONGREAL;  (* a label's or tick's extra motion *)
  labWid: LONGREAL;  (* a label's width, given; 0 if not *)

(* Buf's *)

PROCEDURE Clear*(VAR b: Buf);
BEGIN
  IF b.s = NIL THEN NEW(b.s, 256) END;
  b.n := 0; b.s[0] := 0X
END Clear;

PROCEDURE AddChar*(VAR b: Buf; c: CHAR);
VAR t: Str; i: LONGINT;
BEGIN
  IF b.n + 1 >= LEN(b.s^) THEN
    NEW(t, 2 * LEN(b.s^));
    FOR i := 0 TO b.n - 1 DO t[i] := b.s[i] END;
    b.s := t
  END;
  b.s[b.n] := c; INC(b.n); b.s[b.n] := 0X
END AddChar;

PROCEDURE Add*(VAR b: Buf; s-: ARRAY OF CHAR);
VAR i: LONGINT;
BEGIN
  i := 0;
  WHILE (i < LEN(s)) & (s[i] # 0X) DO AddChar(b, s[i]); INC(i) END
END Add;

(* n as "%d" *)
PROCEDURE AddInt*(VAR b: Buf; n: HUGEINT);
VAR d: ARRAY 24 OF CHAR; i: INTEGER;
BEGIN
  IF n < 0 THEN AddChar(b, "-"); n := -n END;
  i := 0;
  REPEAT d[i] := CHR(ORD("0") + SHORT(SHORT(n MOD 10))); n := n DIV 10; INC(i)
  UNTIL n = 0;
  WHILE i > 0 DO DEC(i); AddChar(b, d[i]) END
END AddInt;

(* x as "%g" *)
PROCEDURE AddG*(VAR b: Buf; x: LONGREAL);
VAR s: ARRAY 400 OF CHAR;
BEGIN
  RoffReals.G(x, s); Add(b, s)
END AddG;

(* b's text, its first max bytes, as snprintf leaves it in a buffer
   of max + 1 *)
PROCEDURE Text*(VAR b: Buf; max: LONGINT): Str;
BEGIN
  IF b.n > max THEN RETURN RoffStrings.Sub(b.s^, 0, max) END;
  RETURN RoffStrings.Sub(b.s^, 0, b.n)
END Text;

(* fmt with x, as a message's snprintf makes it *)
PROCEDURE Fmt1*(fmt-: ARRAY OF CHAR; x: LONGREAL): Str;
VAR a: ARRAY 1 OF LONGREAL;
BEGIN
  a[0] := x;
  RETURN RoffSprintf.Format(fmt, a, 1, RoffSprintf.Max, NIL)
END Fmt1;

PROCEDURE Fmt2*(fmt-: ARRAY OF CHAR; x, y: LONGREAL): Str;
VAR a: ARRAY 2 OF LONGREAL;
BEGIN
  a[0] := x; a[1] := y;
  RETURN RoffSprintf.Format(fmt, a, 2, RoffSprintf.Max, NIL)
END Fmt2;

(* the user's format fmt with x, in a buffer of max + 1, its
   conversions that aren't of doubles warned of (the user's #4b of
   2026-12-14) *)
PROCEDURE Format1*(fmt-: ARRAY OF CHAR; x: LONGREAL; max: INTEGER): Str;
VAR a: ARRAY 1 OF LONGREAL;
BEGIN
  a[0] := x;
  RETURN RoffSprintf.Format(fmt, a, 1, max, GrapInput.Warning)
END Format1;

(* misc.c *)

(* savenum: f the list's nth number *)
PROCEDURE SaveNum*(n: INTEGER; f: LONGREAL);
BEGIN
  IF n < MaxNum THEN num[n] := f END;
  nnum := n + 1;
  IF nnum >= MaxNum THEN GrapInput.Warning("too many numbers") END
END SaveNum;

PROCEDURE SetJust*(j: INTEGER);
BEGIN
  just := SYSTEM.VAL(INTEGER, SYSTEM.VAL(SET, just) + SYSTEM.VAL(SET, j))
END SetJust;

PROCEDURE SetSize*(op: INTEGER; expr: LONGREAL);
BEGIN
  sizeop := op; sizexpr := expr
END SetSize;

(* range: pt's coordinate system's range widened to take it in, but
   on an axis whose range was given *)
PROCEDURE Range*(pt: GrapSym.Point);
VAR p: GrapSym.Obj;
BEGIN
  p := pt.obj;
  IF ~ODD(p.coord) THEN
    IF pt.x > p.pt1.x THEN p.pt1.x := pt.x END;
    IF pt.x < p.pt.x THEN p.pt.x := pt.x END
  END;
  IF ~ODD(p.coord DIV 2) THEN
    IF pt.y > p.pt1.y THEN p.pt1.y := pt.y END;
    IF pt.y < p.pt.y THEN p.pt.y := pt.y END
  END
END Range;

(* halfrange: one axis widened, for a tick at val on side (the C's
   flags as it has them: above) *)
PROCEDURE HalfRange*(p: GrapSym.Obj; side: INTEGER; val: LONGREAL);
BEGIN
  IF ~ODD(p.coord) & ((side = GrapSym.Left) OR (side = GrapSym.Right)) THEN
    IF val < p.pt.y THEN p.pt.y := val END;
    IF val > p.pt1.y THEN p.pt1.y := val END
  ELSIF ~ODD(p.coord DIV 2) & ((side = GrapSym.Top) OR (side = GrapSym.Bot))
  THEN
    IF val < p.pt.x THEN p.pt.x := val END;
    IF val > p.pt1.x THEN p.pt1.x := val END
  END
END HalfRange;

(* -d's traces, on standard output as the C's printf writes them *)
PROCEDURE Trace*(s-: ARRAY OF CHAR);
BEGIN
  RoffOut.String(s)
END Trace;

(* makepoint *)
PROCEDURE MakePoint*(s: GrapSym.Obj; x, y: LONGREAL; VAR p: GrapSym.Point);
VAR b: Buf;
BEGIN
  IF GrapSym.dbg THEN
    Clear(b); Add(b, "makepoint: "); Add(b, s.name^); Add(b, ", ");
    AddG(b, x); AddChar(b, ","); AddG(b, y); AddChar(b, 0AX);
    Trace(b.s^)
  END;
  p.obj := s; p.x := x; p.y := y
END MakePoint;

PROCEDURE MakeAttr*(type: INTEGER; fval: LONGREAL; sval: Str;
  just, op: INTEGER): GrapSym.Attr;
VAR a: GrapSym.Attr;
BEGIN
  NEW(a);
  a.type := type; a.fval := fval; a.sval := sval; a.just := just;
  a.op := op; a.next := NIL;
  RETURN a
END MakeAttr;

PROCEDURE MakeFAttr*(type: INTEGER; fval: LONGREAL): GrapSym.Attr;
BEGIN
  RETURN MakeAttr(type, fval, NIL, 0, 0)
END MakeFAttr;

(* makesattr: a string, with the justification and size gathered,
   which are then forgotten *)
PROCEDURE MakeSAttr*(s: Str): GrapSym.Attr;
VAR a: GrapSym.Attr;
BEGIN
  a := MakeAttr(GrapTables.STRING, sizexpr, s, just, sizeop);
  just := 0; sizeop := 0; sizexpr := 0;
  RETURN a
END MakeSAttr;

(* addattr: ap put at a1's end *)
PROCEDURE AddAttr*(a1, ap: GrapSym.Attr): GrapSym.Attr;
VAR p: GrapSym.Attr;
BEGIN
  IF a1 = NIL THEN RETURN ap END;
  IF ap = NIL THEN RETURN a1 END;
  p := a1;
  WHILE p.next # NIL DO p := p.next END;
  p.next := ap;
  RETURN a1
END AddAttr;

(* label.c's sizeit: ap's text in its size, or in "pointsize"'s *)
PROCEDURE SizeIt(ap: GrapSym.Attr): Str;
VAR b: Buf; n: INTEGER;

  PROCEDURE Sized(size: INTEGER);
  BEGIN
    Add(b, "\s"); AddInt(b, size); Add(b, ap.sval^); Add(b, "\s0")
  END Sized;

BEGIN
  Clear(b);
  IF ap.op = 0 THEN
    IF GrapSym.psSet THEN Sized(GrapSym.pointsize) ELSE RETURN ap.sval END
  ELSE
    n := GrapSym.Int(ap.fval);
    IF (ap.op = ORD("*")) OR (ap.op = ORD("/")) THEN RETURN ap.sval
    ELSIF ap.op = ORD(" ") THEN Sized(n)
    ELSIF ~GrapSym.psSet THEN
      IF ap.op = ORD("+") THEN
        Add(b, "\s+"); AddInt(b, n); Add(b, ap.sval^); Add(b, "\s-"); AddInt(b, n)
      ELSE
        Add(b, "\s-"); AddInt(b, n); Add(b, ap.sval^); Add(b, "\s+"); AddInt(b, n)
      END
    ELSIF ap.op = ORD("+") THEN Sized(GrapSym.pointsize + n)
    ELSE Sized(GrapSym.pointsize - n)
    END
  END;
  RETURN Text(b, BufMax)
END SizeIt;

(* juststr *)
PROCEDURE JustStr*(j: INTEGER; VAR b: Buf);
BEGIN
  IF ODD(j) THEN Add(b, " rjust") END;
  IF ODD(j DIV GrapSym.LJust) THEN Add(b, " ljust") END;
  IF ODD(j DIV GrapSym.Above) THEN Add(b, " above") END;
  IF ODD(j DIV GrapSym.Below) THEN Add(b, " below") END
END JustStr;

(* slprint: a list of strings as pic's box of them *)
PROCEDURE SlPrint*(stringlist: GrapSym.Attr): Str;
VAR b: Buf; ap: GrapSym.Attr; ntext, lastOp, lastJust: INTEGER;
  lastFval: LONGREAL; s: Str;
BEGIN
  lastOp := 0; lastJust := 0; lastFval := 0;
  ntext := 0; ap := stringlist;
  WHILE ap # NIL DO INC(ntext); ap := ap.next END;
  Clear(b); Add(b, "box invis wid 0 ht "); AddInt(b, ntext); Add(b, "*textht");
  ap := stringlist;
  WHILE ap # NIL DO
    IF ap.op = 0 THEN ap.op := lastOp; ap.fval := lastFval
    ELSE lastOp := ap.op; lastFval := ap.fval
    END;
    IF GrapSym.psSet OR (ap.op # 0) THEN s := SizeIt(ap) ELSE s := ap.sval END;
    Add(b, ' "'); Add(b, s^); AddChar(b, '"');
    IF ap.just # 0 THEN lastJust := ap.just END;
    IF lastJust # 0 THEN JustStr(lastJust, b) END;
    ap := ap.next
  END;
  RETURN Text(b, BufMax)
END SlPrint;

(* sprntf: s formatted with the list's values *)
PROCEDURE Sprntf*(s: Str; ap: GrapSym.Attr): Str;
VAR a: ARRAY 4 OF LONGREAL; n: INTEGER; p: GrapSym.Attr;
BEGIN
  n := 0; p := ap;
  WHILE p # NIL DO
    IF n < 4 THEN a[n] := p.fval END;
    INC(n); p := p.next
  END;
  IF n = 0 THEN RETURN s END;
  IF n >= 5 THEN  (* six or more: decision 11, above *)
    GrapInput.Warning("too many expressions in sprintf"); n := 4
  END;
  RETURN RoffSprintf.Format(s^, a, n, SprintfMax, GrapInput.Warning)
END Sprntf;

(* label.c *)

PROCEDURE LabelWid*(amt: LONGREAL);
BEGIN
  labWid := amt + 0.00001D0
END LabelWid;

(* labelmove: dir UP or DOWN (their tokens), or a side *)
PROCEDURE LabelMove*(dir: INTEGER; amt: LONGREAL);
BEGIN
  IF dir = GrapTables.UP THEN labUp := labUp + amt
  ELSIF dir = GrapTables.DOWN THEN labUp := labUp - amt
  ELSIF dir = GrapSym.Left THEN labRt := labRt - amt
  ELSIF dir = GrapSym.Right THEN labRt := labRt + amt
  END
END LabelMove;

(* lab_adjust *)
PROCEDURE LabAdjust*;
BEGIN
  IF (labUp # 0) OR (labRt # 0) THEN
    GrapOut.String(" + ("); GrapOut.G(labRt); GrapOut.Char(",");
    GrapOut.G(labUp); GrapOut.Char(")")
  END
END LabAdjust;

(* label: the strings put at the frame's side *)
PROCEDURE Label*(side: INTEGER; stringlist: GrapSym.Attr);
VAR ap: GrapSym.Attr; m: LONGINT; s: Str;
BEGIN
  GrapOut.Char(09X); GrapOut.String("textht = "); GrapOut.G(textht); GrapOut.Ln;
  IF labWid # 0 THEN
    GrapOut.Char(09X); GrapOut.String("textwid = "); GrapOut.G(labWid); GrapOut.Ln;
    labWid := 0
  ELSIF (side = GrapSym.Left) OR (side = GrapSym.Right) THEN
    textwid := 0; ap := stringlist;
    WHILE ap # NIL DO
      m := RoffStrings.Length(ap.sval^);
      IF m > textwid THEN textwid := m END;
      ap := ap.next
    END;
    textwid := textwid / 15;
    GrapOut.Char(09X); GrapOut.String("textwid = "); GrapOut.G(textwid); GrapOut.Ln
  END;
  s := SlPrint(stringlist);
  GrapOut.String("Label:"); GrapOut.Char(09X); GrapOut.String(s^);
  IF (side = GrapSym.Bot) OR (side = 0) THEN
    GrapOut.String(" with .n at Frame.s - (0,2 * textht)")
  ELSIF side = GrapSym.Left THEN
    GrapOut.String(" wid textwid with .e at Frame.w - (0.2,0)")
  ELSIF side = GrapSym.Right THEN
    GrapOut.String(" wid textwid with .w at Frame.e + (0.2,0)")
  ELSIF side = GrapSym.Top THEN
    GrapOut.String(" with .s at Frame.n + (0,2 * textht)")
  END;
  LabAdjust;
  GrapOut.Ln
END Label;

(* ticks.c's desc_str: a line's description, as pic's *)
PROCEDURE DescStr*(a: GrapSym.Attr): Str;
VAR b: Buf;
BEGIN
  Clear(b);
  IF a # NIL THEN
    IF a.type = GrapTables.DOT THEN Add(b, "dotted")
    ELSIF a.type = GrapTables.DASH THEN Add(b, "dashed")
    ELSIF a.type = GrapTables.INVIS THEN Add(b, "invis")
    END;
    IF a.fval # 0 THEN AddChar(b, " "); AddG(b, a.fval) END
  END;
  RETURN Text(b, 49)
END DescStr;

BEGIN
  nnum := 0; just := 0; sizeop := 0; sizexpr := 0;
  textht := 1.0D0 / 6.0D0; textwid := 1;
  labUp := 0; labRt := 0; labWid := 0
END GrapAttr.
