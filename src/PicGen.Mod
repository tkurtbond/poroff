MODULE PicGen;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* PicGen: the objects of a picture made from the attributes the
   parser gathered: boxes, circles and ellipses, lines, arrows and
   splines, arcs, moves, text, troff lines, and the blocks [...] and
   groups {...}.

   Ported from heirloom-doctools' pic/boxgen.c, circgen.c, linegen.c,
   arcgen.c, movegen.c, textgen.c and blockgen.c at 2e9b0c6, under
   their licence, the Lucent Public License 1.02
   (LICENSE.d/LUCENT.LICENSE). Their header:

	Changes by Gunnar Ritter, Freiburg i. Br., Germany, October 2005.

	Derived from Plan 9 v4 /sys/src/cmd/pic/

	Copyright (C) 2003, Lucent Technologies Inc. and others.
	All Rights Reserved.

	Distributed under the terms of the Lucent Public License Version 1.02.

	Sccsid @(#)boxgen.c	1.2 (gritter) 10/18/05
	Sccsid @(#)circgen.c	1.3 (gritter) 10/18/05
	Sccsid @(#)linegen.c	1.3 (gritter) 10/25/05
	Sccsid @(#)arcgen.c	1.3 (gritter) 10/18/05
	Sccsid @(#)movegen.c	1.2 (gritter) 10/18/05
	Sccsid @(#)textgen.c	1.2 (gritter) 10/18/05
	Sccsid @(#)blockgen.c	1.3 (gritter) 10/18/05

   What the C does, which this keeps:
   - Each generator remembers what it made last ("same"), across
     pictures, in its statics.
   - An attribute is read by the field its kind wants: an attribute
     with no value given (a "height" with no expression) reads 0.
   - An object's values are floats: a value is rounded so as it is
     stored, and the C's arithmetic on two floats is done in float
     (RoffReals.Single), on a float and a double in double.

   What it fixes (decision 11):
   - A line of more than 500 pieces wrote past linegen's arrays; here
     they grow. "with .c" on a line read its second piece, which it
     might not have and the C never set; here it is 0.
   - A place that isn't one is a place at 0,0 (PicObj.Safe).
   - A block nested 20 deep kept its names past the end of the stack
     (PicSym.stack has room for them).
   - A conversion of a double to an int out of the int's range (the
     arrowhead's style) gives x86's lowest int (PicMath.Int). *)

IMPORT SYSTEM, RoffOut, RoffReals, PicSym, PicInput, PicObj, PicMath, T := PicTables;

CONST
  HT = 0.5D0; WID = 0.75D0;  (* pic.h's HT and WID *)
  HT2 = HT / 2; HT5 = HT / 5; HT10 = HT / 10; WID2 = 0.375D0;
  PI = 3.1415926535897932384626433832795028841971693993751D0;

TYPE
  Object = PicObj.Object;
  Reals = POINTER TO ARRAY OF LONGREAL;

  (* a {...}'s place and direction before it *)
  Brace = RECORD
    x, y: LONGREAL;
    hvmode: INTEGER
  END;

VAR
  boxPrevH, boxPrevW: LONGREAL;  (* boxgen's prevh, prevw *)
  rad, rad2: ARRAY 2 OF LONGREAL;  (* circgen's, of a circle and an ellipse *)
  linePrevDx, linePrevDy: LONGREAL;  (* linegen's prevdx, prevdy *)
  movePrevDx, movePrevDy: LONGREAL;  (* movegen's prevdx, prevdy *)
  bracestack: ARRAY PicSym.NBrack OF Brace;
  nbstack: INTEGER;
  xtab, ytab: ARRAY 4 OF INTEGER;  (* a unit step in each direction *)
  dtox, dtoy, dctrx, dctry, nexthv: ARRAY 2, 4 OF INTEGER;  (* arcgen's *)
  dx, dy: Reals;  (* linegen's pieces *)

(* a | b *)
PROCEDURE Or(a, b: INTEGER): INTEGER;
BEGIN
  RETURN SYSTEM.VAL(INTEGER, SYSTEM.VAL(SET, a) + SYSTEM.VAL(SET, b))
END Or;

PROCEDURE Debug(): BOOLEAN;
BEGIN
  RETURN PicInput.dbg # 0
END Debug;

(* " <s><x>" pieces of -d's trace *)
PROCEDURE S(s-: ARRAY OF CHAR);
BEGIN
  RoffOut.String(s)
END S;

PROCEDURE G(x: LONGREAL);
BEGIN
  PicObj.OutG(x)
END G;

PROCEDURE F(x: LONGREAL): REAL;
BEGIN
  RETURN SHORT(x)
END F;

(* the current point moved on by w, h in hvmode's direction *)
PROCEDURE Advance(w, h: LONGREAL);
BEGIN
  CASE PicObj.hvmode OF
  | PicObj.RDir: PicObj.curx := PicObj.curx + w
  | PicObj.LDir: PicObj.curx := PicObj.curx - w
  | PicObj.UDir: PicObj.cury := PicObj.cury + h
  | PicObj.DDir: PicObj.cury := PicObj.cury - h
  END
END Advance;

(* the current point to the edge x0..x1, y0..y1 in hvmode's direction *)
PROCEDURE ToEdge(x0, y0, x1, y1: LONGREAL);
BEGIN
  CASE PicObj.hvmode OF
  | PicObj.RDir: PicObj.curx := x1
  | PicObj.LDir: PicObj.curx := x0
  | PicObj.UDir: PicObj.cury := y1
  | PicObj.DDir: PicObj.cury := y0
  END
END ToEdge;

(* "with": how far a box-like w by h moves for its corner to be at the
   current point *)
PROCEDURE With(with: INTEGER; w, h: LONGREAL; VAR xwith, ywith: LONGREAL);
BEGIN
  CASE with OF
  | T.NORTH: ywith := -h / 2
  | T.SOUTH: ywith := h / 2
  | T.EAST: xwith := -w / 2
  | T.WEST: xwith := w / 2
  | T.NE: xwith := -w / 2; ywith := -h / 2
  | T.SE: xwith := -w / 2; ywith := h / 2
  | T.NW: xwith := w / 2; ywith := -h / 2
  | T.SW: xwith := w / 2; ywith := h / 2
  ELSE
  END
END With;

PROCEDURE At(o: Object);
BEGIN
  o := PicObj.Safe(o);
  PicObj.curx := o.x; PicObj.cury := o.y
END At;

(* a dot or dash attribute's spacing *)
PROCEDURE DashVal(VAR a: PicObj.Attr): LONGREAL;
BEGIN
  IF a.sub = PicSym.Default THEN RETURN PicInput.GetFval("dashwid") END;
  RETURN a.val.f
END DashVal;

PROCEDURE FillVal(VAR a: PicObj.Attr): LONGREAL;
BEGIN
  IF a.sub = PicSym.Default THEN RETURN PicInput.GetFval("fillval") END;
  RETURN a.val.f
END FillVal;

(* a move's or line's step: the attribute's value, or def *)
PROCEDURE Step(VAR a: PicObj.Attr; def: LONGREAL): LONGREAL;
BEGIN
  IF a.sub = PicSym.Default THEN RETURN def END;
  RETURN a.val.f
END Step;

(* boxgen *)
PROCEDURE Box*(): Object;
VAR i, at, battr, with: INTEGER; ddval, fillval, xwith, ywith, h, w, x0, y0, x1, y1: LONGREAL;
  p: Object;
BEGIN
  h := PicInput.GetFval("boxht"); w := PicInput.GetFval("boxwid");
  at := 0; battr := 0; with := 0; ddval := 0; fillval := 0; xwith := 0; ywith := 0;
  FOR i := 0 TO PicObj.nattr - 1 DO
    CASE PicObj.attr[i].type OF
    | T.HEIGHT: h := PicObj.attr[i].val.f
    | T.WIDTH: w := PicObj.attr[i].val.f
    | T.SAME: h := boxPrevH; w := boxPrevW
    | T.WITHTOK: with := PicObj.attr[i].val.i
    | T.AT: At(PicObj.attr[i].val.o); INC(at)
    | PicSym.Invis: battr := Or(battr, PicSym.Invis)
    | T.NOEDGE: battr := Or(battr, PicSym.NoEdgeBit)
    | T.DOT, T.DASH:
      IF PicObj.attr[i].type = T.DOT THEN battr := Or(battr, PicSym.DotBit)
      ELSE battr := Or(battr, PicSym.DashBit)
      END;
      ddval := DashVal(PicObj.attr[i])
    | T.FILL:
      battr := Or(battr, PicSym.FillBit); fillval := FillVal(PicObj.attr[i])
    | T.TEXTATTR: PicObj.SaveText(PicObj.attr[i].sub, PicObj.attr[i].val.p)
    ELSE
    END
  END;
  IF with # 0 THEN
    With(with, w, h, xwith, ywith);
    PicObj.curx := PicObj.curx + xwith; PicObj.cury := PicObj.cury + ywith
  END;
  IF at = 0 THEN Advance(w / 2, h / 2) END;
  x0 := PicObj.curx - w / 2; y0 := PicObj.cury - h / 2;
  x1 := PicObj.curx + w / 2; y1 := PicObj.cury + h / 2;
  PicObj.Extreme(x0, y0); PicObj.Extreme(x1, y1);
  p := PicObj.MakeNode(T.BOX, 2);
  p.val[0] := F(w); p.val[1] := F(h);
  p.attr := battr; p.ddval := F(ddval); p.fillval := F(fillval);
  IF Debug() THEN
    S("B "); G(x0); S(" "); G(y0); S(" "); G(x1); S(" "); G(y1); S(" at ");
    G(PicObj.curx); S(" "); G(PicObj.cury); S(", h="); G(h); S(", w="); G(w);
    RoffOut.Ln
  END;
  ToEdge(x0, y0, x1, y1);
  boxPrevH := h; boxPrevW := w;
  RETURN p
END Box;

(* circgen: a circle or an ellipse *)
PROCEDURE Circle*(type: INTEGER): Object;
VAR i, at, t, with, battr: INTEGER; xwith, ywith, r, r2, ddval, fillval, m: LONGREAL;
  p: Object; msg: ARRAY 80 OF CHAR; k: INTEGER; num: ARRAY 400 OF CHAR;
BEGIN
  battr := 0; at := 0; with := 0; xwith := 0; ywith := 0; fillval := 0; ddval := 0;
  r := 0; r2 := 0;
  IF type = T.CIRCLE THEN t := 0 ELSE t := 1 END;
  IF type = T.CIRCLE THEN r := PicInput.GetFval("circlerad"); r2 := r
  ELSIF type = T.ELLIPSE THEN
    r := PicInput.GetFval("ellipsewid") / 2; r2 := PicInput.GetFval("ellipseht") / 2
  END;
  FOR i := 0 TO PicObj.nattr - 1 DO
    CASE PicObj.attr[i].type OF
    | T.TEXTATTR: PicObj.SaveText(PicObj.attr[i].sub, PicObj.attr[i].val.p)
    | T.RADIUS: r := PicObj.attr[i].val.f
    | T.DIAMETER, T.WIDTH: r := PicObj.attr[i].val.f / 2
    | T.HEIGHT: r2 := PicObj.attr[i].val.f / 2
    | T.SAME: r := rad[t]; r2 := rad2[t]
    | T.WITHTOK: with := PicObj.attr[i].val.i
    | T.AT: At(PicObj.attr[i].val.o); INC(at)
    | PicSym.Invis: battr := Or(battr, PicSym.Invis)
    | T.NOEDGE: battr := Or(battr, PicSym.NoEdgeBit)
    | T.DOT, T.DASH:
      IF PicObj.attr[i].type = T.DOT THEN battr := Or(battr, PicSym.DotBit)
      ELSE battr := Or(battr, PicSym.DashBit)
      END;
      ddval := DashVal(PicObj.attr[i])
    | T.FILL:
      battr := Or(battr, PicSym.FillBit); fillval := FillVal(PicObj.attr[i])
    ELSE
    END
  END;
  IF type = T.CIRCLE THEN r2 := r END;
  IF with # 0 THEN
    CASE with OF
    | T.NORTH: ywith := -r2
    | T.SOUTH: ywith := r2
    | T.EAST: xwith := -r
    | T.WEST: xwith := r
    | T.NE: xwith := -r * 0.707D0; ywith := -r2 * 0.707D0
    | T.SE: xwith := -r * 0.707D0; ywith := r2 * 0.707D0
    | T.NW: xwith := r * 0.707D0; ywith := -r2 * 0.707D0
    | T.SW: xwith := r * 0.707D0; ywith := r2 * 0.707D0
    ELSE
    END;
    PicObj.curx := PicObj.curx + xwith; PicObj.cury := PicObj.cury + ywith
  END;
  IF at = 0 THEN Advance(r, r2) END;
  p := PicObj.MakeNode(type, 2);
  p.val[0] := F(r); rad[t] := p.val[0];
  p.val[1] := F(r2); rad2[t] := p.val[1];
  IF (r <= 0) OR (r2 <= 0) THEN
    IF type = T.CIRCLE THEN msg := "circle" ELSE msg := "ellipse" END;
    k := 0; WHILE msg[k] # 0X DO INC(k) END;
    PicObj.Append(msg, k, " has invalid radius ");
    IF r < r2 THEN m := r ELSE m := r2 END;
    RoffReals.G(m, num); PicObj.Append(msg, k, num);
    (* the C's message ended in a newline, so " near file:line" went
       on a line of its own; dropped (the user's #4b of 2026-12-13) *)
    PicInput.Warning(msg)
  END;
  p.attr := battr; p.ddval := F(ddval); p.fillval := F(fillval);
  PicObj.Extreme(PicObj.curx + r, PicObj.cury + r2);
  PicObj.Extreme(PicObj.curx - r, PicObj.cury - r2);
  IF Debug() THEN
    IF type = T.CIRCLE THEN
      S("C "); G(PicObj.curx); S(" "); G(PicObj.cury); S(" "); G(r); RoffOut.Ln
    ELSIF type = T.ELLIPSE THEN
      S("E "); G(PicObj.curx); S(" "); G(PicObj.cury); S(" "); G(r); S(" "); G(r2);
      RoffOut.Ln
    END
  END;
  Advance(r, r2);
  RETURN p
END Circle;

(* linegen's piece n, made room for *)
PROCEDURE Room(n: INTEGER);
VAR a, b: Reals; i: INTEGER;
BEGIN
  IF n >= LEN(dx^) THEN
    NEW(a, 2 * n); NEW(b, 2 * n);
    FOR i := 0 TO SHORT(LEN(dx^)) - 1 DO a[i] := dx[i]; b[i] := dy[i] END;
    FOR i := SHORT(LEN(dx^)) TO 2 * n - 1 DO a[i] := 0; b[i] := 0 END;
    dx := a; dy := b
  END
END Room;

(* linegen: a line, an arrow or a spline *)
PROCEDURE Line*(type: INTEGER): Object;
VAR i, j, some, head, ddtype, invis, chop, battr, with, ndxy: INTEGER;
  ddval, chop1, chop2, x0, y0, x1, y1, fillval, theta, defx, defy, xwith, ywith,
  nx, ny, prevw, prevh, ex, ey, xi, yi, xi1, yi1: LONGREAL;
  p, ppos: Object;

  (* the piece so far ended, a new one begun *)
  PROCEDURE Next;
  BEGIN
    IF some # 0 THEN
      nx := nx + dx[ndxy]; ny := ny + dy[ndxy];
      INC(ndxy); Room(ndxy + 1);
      dx[ndxy] := 0; dy[ndxy] := 0; some := 0
    END
  END Next;

BEGIN
  FOR i := 0 TO SHORT(LEN(dx^)) - 1 DO dx[i] := 0; dy[i] := 0 END;
  nx := PicObj.curx; ny := PicObj.cury;
  defx := PicInput.GetFval("linewid"); defy := PicInput.GetFval("lineht");
  prevh := PicInput.GetFval("arrowht"); prevw := PicInput.GetFval("arrowwid");
  ndxy := 0; some := 0; head := 0; invis := 0; battr := 0; with := 0;
  chop := 0; chop1 := 0; chop2 := 0; ddtype := 0; ddval := 0; xwith := 0; ywith := 0;
  fillval := 0;
  FOR i := 0 TO PicObj.nattr - 1 DO
    CASE PicObj.attr[i].type OF
    | T.TEXTATTR: PicObj.SaveText(PicObj.attr[i].sub, PicObj.attr[i].val.p)
    | T.HEAD: head := head + PicObj.attr[i].val.i
    | PicSym.Invis: invis := PicSym.Invis
    | T.NOEDGE: battr := Or(battr, PicSym.NoEdgeBit)
    | T.DOT, T.DASH:
      IF PicObj.attr[i].type = T.DOT THEN ddtype := PicSym.DotBit
      ELSE ddtype := PicSym.DashBit
      END;
      ddval := DashVal(PicObj.attr[i])
    | T.SAME: dx[ndxy] := linePrevDx; dy[ndxy] := linePrevDy; INC(some)
    | T.LEFT:
      dx[ndxy] := dx[ndxy] - Step(PicObj.attr[i], defx); INC(some);
      PicObj.hvmode := PicObj.LDir
    | T.RIGHT:
      dx[ndxy] := dx[ndxy] + Step(PicObj.attr[i], defx); INC(some);
      PicObj.hvmode := PicObj.RDir
    | T.UP:
      dy[ndxy] := dy[ndxy] + Step(PicObj.attr[i], defy); INC(some);
      PicObj.hvmode := PicObj.UDir
    | T.DOWN:
      dy[ndxy] := dy[ndxy] - Step(PicObj.attr[i], defy); INC(some);
      PicObj.hvmode := PicObj.DDir
    | T.HEIGHT: prevh := PicObj.attr[i].val.f
    | T.WIDTH: prevw := PicObj.attr[i].val.f
    | T.TOTOK:
      Next;
      ppos := PicObj.Safe(PicObj.attr[i].val.o);
      dx[ndxy] := ppos.x - nx; dy[ndxy] := ppos.y - ny; INC(some)
    | T.BYTOK:
      Next;
      ppos := PicObj.Safe(PicObj.attr[i].val.o);
      dx[ndxy] := ppos.x; dy[ndxy] := ppos.y; INC(some)
    | T.THENTOK: Next
    | T.FROM, T.AT:
      ppos := PicObj.Safe(PicObj.attr[i].val.o);
      PicObj.curx := ppos.x; nx := PicObj.curx;
      PicObj.cury := ppos.y; ny := PicObj.cury
    | T.WITHTOK: with := PicObj.attr[i].val.i
    | T.CHOP:
      IF PicObj.attr[i].sub # T.PLACENAME THEN
        IF chop = 0 THEN chop1 := PicObj.attr[i].val.f; chop2 := chop1
        ELSE chop2 := PicObj.attr[i].val.f
        END
      END;
      INC(chop)
    | T.FILL:
      battr := Or(battr, PicSym.FillBit); fillval := FillVal(PicObj.attr[i])
    ELSE
    END
  END;
  IF with # 0 THEN
    IF with = PicSym.Center THEN
      xwith := (dx[1] - dx[0]) / 2; ywith := (dy[1] - dy[0]) / 2
    END;
    FOR i := 0 TO ndxy - 1 DO
      dx[i] := dx[i] - xwith; dy[i] := dy[i] - ywith
    END;
    PicObj.curx := PicObj.curx + xwith; PicObj.cury := PicObj.cury + ywith
  END;
  IF some # 0 THEN
    nx := nx + dx[ndxy]; ny := ny + dy[ndxy];
    INC(ndxy);
    defx := dx[ndxy - 1]; defy := dy[ndxy - 1]
  ELSE
    defx := defx * xtab[PicObj.hvmode]; defy := defy * ytab[PicObj.hvmode];
    dx[ndxy] := defx; dy[ndxy] := defy;
    INC(ndxy);
    nx := nx + defx; ny := ny + defy
  END;
  Room(ndxy);
  linePrevDx := defx; linePrevDy := defy;
  IF chop # 0 THEN
    IF (chop = 1) & (chop1 = 0) THEN
      chop1 := PicInput.GetFval("circlerad"); chop2 := chop1
    END;
    theta := PicMath.Atan2(dy[0], dx[0]);
    x0 := chop1 * PicMath.Cos(theta); y0 := chop1 * PicMath.Sin(theta);
    PicObj.curx := PicObj.curx + x0; PicObj.cury := PicObj.cury + y0;
    dx[0] := dx[0] - x0; dy[0] := dy[0] - y0;
    theta := PicMath.Atan2(dy[ndxy - 1], dx[ndxy - 1]);
    x1 := chop2 * PicMath.Cos(theta); y1 := chop2 * PicMath.Sin(theta);
    nx := nx - x1; ny := ny - y1;
    dx[ndxy - 1] := dx[ndxy - 1] - x1; dy[ndxy - 1] := dy[ndxy - 1] - y1;
    IF Debug() THEN
      S("chopping "); G(x0); S(" "); G(y0); S(" "); G(x1); S(" "); G(y1);
      S("; cur="); G(PicObj.curx); S(","); G(PicObj.cury);
      S(" end="); G(nx); S(","); G(ny); RoffOut.Ln
    END
  END;
  p := PicObj.MakeNode(type, 5 + 2 * ndxy);
  p.val[0] := F(nx); PicObj.curx := p.val[0];
  p.val[1] := F(ny); PicObj.cury := p.val[1];
  IF (head # 0) OR (type = T.ARROW) THEN
    p.nhead := PicMath.Int(PicInput.GetFval("arrowhead"));
    p.val[2] := F(prevw); p.val[3] := F(prevh);
    IF head = 0 THEN head := PicSym.Head2 END
  END;
  p.attr := Or(Or(head, invis), Or(ddtype, battr));
  p.fillval := F(fillval);
  p.val[4] := ndxy;
  nx := p.x; ny := p.y;
  j := 5;
  FOR i := 0 TO ndxy - 1 DO
    p.val[j] := F(dx[i]); p.val[j + 1] := F(dy[i]);
    IF (type = T.LINE) OR (type = T.ARROW) THEN
      nx := nx + dx[i]; ny := ny + dy[i];
      PicObj.Extreme(nx, ny)
    ELSIF (type = T.SPLINE) & (i < ndxy - 1) THEN
      (* the spline's extreme near this point, about: from midway
         between the points before and after it, three quarters of
         the way to it *)
      xi := nx + dx[i]; yi := ny + dy[i];
      xi1 := xi + dx[i + 1]; yi1 := yi + dy[i + 1];
      ex := (nx + xi1) / 2; ey := (ny + yi1) / 2;
      ex := ex + 0.75D0 * (xi - ex); ey := ey + 0.75D0 * (yi - ey);
      PicObj.Extreme(ex, ey);
      nx := xi; ny := yi
    END;
    INC(j, 2)
  END;
  p.ddval := F(ddval);
  IF Debug() THEN
    S("S or L from "); G(p.x); S(" "); G(p.y); S(" to "); G(PicObj.curx); S(" ");
    G(PicObj.cury); S(" with "); RoffOut.Int(ndxy); S(" elements:"); RoffOut.Ln;
    j := 5;
    FOR i := 0 TO ndxy - 1 DO
      G(p.val[j]); S(" "); G(p.val[j + 1]); RoffOut.Ln; INC(j, 2)
    END
  END;
  PicObj.Extreme(p.x, p.y);
  PicObj.Extreme(PicObj.curx, PicObj.cury);
  RETURN p
END Line;

(* quadrant: which quarter x, y is in, counter-clockwise from the
   north-east, 0 at the centre *)
PROCEDURE Quadrant(x, y: LONGREAL): INTEGER;
BEGIN
  IF (x >= 0) & (y > 0) THEN RETURN 1
  ELSIF (x < 0) & (y >= 0) THEN RETURN 2
  ELSIF (x <= 0) & (y < 0) THEN RETURN 3
  ELSIF (x > 0) & (y <= 0) THEN RETURN 4
  ELSE RETURN 0
  END
END Quadrant;

(* arc_extreme (Eric Grosse, 24 May 84): the extremes widened to an
   arc's bounding box, from its start x0, y0 to its end x1, y1 about
   xc, yc: its ends, and whichever of the north, west, south and east
   points of its circle it passes *)
PROCEDURE ArcExtreme(x0, y0, x1, y1, xc, yc: LONGREAL);
VAR r, xmin, ymin, xmax, ymax: LONGREAL; j, k: INTEGER;
BEGIN
  x0 := x0 - xc; y0 := y0 - yc;
  x1 := x1 - xc; y1 := y1 - yc;
  IF x0 < x1 THEN xmin := x0 ELSE xmin := x1 END;
  IF y0 < y1 THEN ymin := y0 ELSE ymin := y1 END;
  IF x0 > x1 THEN xmax := x0 ELSE xmax := x1 END;
  IF y0 > y1 THEN ymax := y0 ELSE ymax := y1 END;
  r := PicMath.Root(x0 * x0 + y0 * y0);
  IF r > 0 THEN
    j := Quadrant(x0, y0); k := Quadrant(x1, y1);
    IF (j = k) & (y1 * x0 < x1 * y0) THEN
      (* as complex numbers, Im(z1/z0) < 0: the long way round *)
      IF xmin > -r THEN xmin := -r END;
      IF ymin > -r THEN ymin := -r END;
      IF xmax < r THEN xmax := r END;
      IF ymax < r THEN ymax := r END
    ELSIF k # 0 THEN
      (* an end at the centre (quadrant 0) went round for ever *)
      WHILE j # k DO
        CASE j OF
        | 1: IF ymax < r THEN ymax := r END
        | 2: IF xmin > -r THEN xmin := -r END
        | 3: IF ymin > -r THEN ymin := -r END
        | 4: IF xmax < r THEN xmax := r END
        END;
        j := j MOD 4 + 1
      END
    END
  END;
  PicObj.Extreme(xmin + xc, ymin + yc);
  PicObj.Extreme(xmax + xc, ymax + yc)
END ArcExtreme;

(* arcgen: an arc of a circle *)
PROCEDURE Arc*(type: INTEGER): Object;
VAR i, head, to, at, cw, invis, battr: INTEGER;
  dx2, dy2, ht, phi, r, d, fromx, fromy, tox, toy, fillval, temp, prevw, prevh, prevrad: LONGREAL;
  p, ppos: Object;
BEGIN
  prevrad := PicInput.GetFval("arcrad");
  prevh := PicInput.GetFval("arrowht"); prevw := PicInput.GetFval("arrowwid");
  fromx := PicObj.curx; fromy := PicObj.cury; tox := 0; toy := 0; fillval := 0;
  head := 0; to := 0; at := 0; cw := 0; invis := 0; battr := 0;
  FOR i := 0 TO PicObj.nattr - 1 DO
    CASE PicObj.attr[i].type OF
    | T.TEXTATTR: PicObj.SaveText(PicObj.attr[i].sub, PicObj.attr[i].val.p)
    | T.HEAD: head := head + PicObj.attr[i].val.i
    | PicSym.Invis: invis := PicSym.Invis
    | T.HEIGHT: prevh := PicObj.attr[i].val.f
    | T.WIDTH: prevw := PicObj.attr[i].val.f
    | T.RADIUS: prevrad := PicObj.attr[i].val.f
    | T.DIAMETER: prevrad := PicObj.attr[i].val.f / 2
    | T.CW: cw := 1
    | T.FROM:
      ppos := PicObj.Safe(PicObj.attr[i].val.o); fromx := ppos.x; fromy := ppos.y
    | T.TOTOK:
      ppos := PicObj.Safe(PicObj.attr[i].val.o); tox := ppos.x; toy := ppos.y; INC(to)
    | T.AT: At(PicObj.attr[i].val.o); at := 1
    | T.UP: PicObj.hvmode := PicObj.UDir
    | T.DOWN: PicObj.hvmode := PicObj.DDir
    | T.RIGHT: PicObj.hvmode := PicObj.RDir
    | T.LEFT: PicObj.hvmode := PicObj.LDir
    | T.FILL:
      battr := Or(battr, PicSym.FillBit); fillval := FillVal(PicObj.attr[i])
    ELSE
    END
  END;
  IF (at = 0) & (to = 0) THEN
    PicObj.curx := fromx + prevrad * dctrx[cw, PicObj.hvmode];
    PicObj.cury := fromy + prevrad * dctry[cw, PicObj.hvmode];
    tox := fromx + prevrad * dtox[cw, PicObj.hvmode];
    toy := fromy + prevrad * dtoy[cw, PicObj.hvmode];
    PicObj.hvmode := nexthv[cw, PicObj.hvmode]
  ELSIF at = 0 THEN
    dx2 := (tox - fromx) / 2; dy2 := (toy - fromy) / 2;
    IF cw # 0 THEN phi := PicMath.Atan2(dy2, dx2) - PI / 2
    ELSE phi := PicMath.Atan2(dy2, dx2) + PI / 2
    END;
    IF prevrad <= 0 THEN prevrad := dx2 * dx2 + dy2 * dy2 END;
    (* a radius too small for the ends doubled until it is not; a
       radius of 0 with the ends the same doubled for ever *)
    r := prevrad;
    LOOP
      d := r * r - (dx2 * dx2 + dy2 * dy2);
      IF ~(d <= 0) OR (r = 0) THEN EXIT END;
      r := r * 2
    END;
    prevrad := r;
    ht := PicMath.Root(d);
    PicObj.curx := fromx + dx2 + ht * PicMath.Cos(phi);
    PicObj.cury := fromy + dy2 + ht * PicMath.Sin(phi);
    IF Debug() THEN
      S("dx2,dy2="); G(dx2); S(","); G(dy2); S(", phi="); G(phi); S(", r,ht=");
      G(r); S(","); G(ht); RoffOut.Ln
    END
  ELSIF to = 0 THEN
    tox := fromx + prevrad * dtox[cw, PicObj.hvmode];
    toy := fromy + prevrad * dtoy[cw, PicObj.hvmode];
    PicObj.hvmode := nexthv[cw, PicObj.hvmode]
  END;
  IF cw # 0 THEN
    (* the ends and the heads change places *)
    temp := fromx; fromx := tox; tox := temp;
    temp := fromy; fromy := toy; toy := temp;
    IF head = PicSym.Head1 THEN head := PicSym.Head2
    ELSIF head = PicSym.Head2 THEN head := PicSym.Head1
    END
  END;
  p := PicObj.MakeNode(type, 7);
  ArcExtreme(fromx, fromy, tox, toy, PicObj.curx, PicObj.cury);
  p.val[0] := F(fromx); p.val[1] := F(fromy);
  p.val[2] := F(tox); p.val[3] := F(toy);
  IF cw # 0 THEN PicObj.curx := fromx; PicObj.cury := fromy
  ELSE PicObj.curx := tox; PicObj.cury := toy
  END;
  p.val[4] := F(prevw); p.val[5] := F(prevh); p.val[6] := F(prevrad);
  IF cw # 0 THEN
    p.attr := Or(Or(head, PicSym.CwArc), Or(invis, battr))
  ELSE
    p.attr := Or(head, Or(invis, battr))
  END;
  p.fillval := F(fillval);
  IF head # 0 THEN p.nhead := PicMath.Int(PicInput.GetFval("arrowhead")) END;
  IF Debug() THEN
    S("arc rad "); G(prevrad); S(" at "); G(p.x); S(" "); G(p.y); S(" from ");
    G(p.val[0]); S(" "); G(p.val[1]); S(" to "); G(p.val[2]); S(" "); G(p.val[3]);
    S(" head "); G(p.val[4]); S(" "); G(p.val[5]); RoffOut.Ln
  END;
  RETURN p
END Arc;

(* movegen *)
PROCEDURE Move*(): Object;
VAR i, some: INTEGER; defx, defy, ddx, ddy: LONGREAL; p, ppos: Object;
BEGIN
  defx := PicInput.GetFval("movewid"); defy := PicInput.GetFval("moveht");
  ddx := 0; ddy := 0; some := 0;
  FOR i := 0 TO PicObj.nattr - 1 DO
    CASE PicObj.attr[i].type OF
    | T.TEXTATTR: PicObj.SaveText(PicObj.attr[i].sub, PicObj.attr[i].val.p)
    | T.SAME: ddx := movePrevDx; ddy := movePrevDy; INC(some)
    | T.LEFT:
      ddx := ddx - Step(PicObj.attr[i], defx); INC(some); PicObj.hvmode := PicObj.LDir
    | T.RIGHT:
      ddx := ddx + Step(PicObj.attr[i], defx); INC(some); PicObj.hvmode := PicObj.RDir
    | T.UP:
      ddy := ddy + Step(PicObj.attr[i], defy); INC(some); PicObj.hvmode := PicObj.UDir
    | T.DOWN:
      ddy := ddy - Step(PicObj.attr[i], defy); INC(some); PicObj.hvmode := PicObj.DDir
    | T.TOTOK:
      ppos := PicObj.Safe(PicObj.attr[i].val.o);
      ddx := ppos.x - PicObj.curx; ddy := ppos.y - PicObj.cury; INC(some)
    | T.BYTOK:
      ppos := PicObj.Safe(PicObj.attr[i].val.o); ddx := ppos.x; ddy := ppos.y; INC(some)
    | T.FROM, T.AT: At(PicObj.attr[i].val.o)
    ELSE
    END
  END;
  IF some # 0 THEN defx := ddx; defy := ddy
  ELSE defx := defx * xtab[PicObj.hvmode]; defy := defy * ytab[PicObj.hvmode]
  END;
  movePrevDx := defx; movePrevDy := defy;
  PicObj.Extreme(PicObj.curx, PicObj.cury);
  PicObj.curx := PicObj.curx + defx; PicObj.cury := PicObj.cury + defy;
  PicObj.Extreme(PicObj.curx, PicObj.cury);
  p := PicObj.MakeNode(T.MOVE, 0);
  IF Debug() THEN
    S("M "); G(PicObj.curx); S(" "); G(PicObj.cury); RoffOut.Ln
  END;
  RETURN p
END Move;

(* textgen: a text object, its strings in the attributes *)
PROCEDURE Text*(): Object;
VAR i, sub, nstr, at, with, hset, invis: INTEGER;
  xwith, ywith, h, w, x0, y0, x1, y1: LONGREAL; p: Object;
BEGIN
  at := 0; with := 0; nstr := 0; hset := 0; invis := 0;
  h := PicInput.GetFval("textht"); w := PicInput.GetFval("textwid");
  FOR i := 0 TO PicObj.nattr - 1 DO
    CASE PicObj.attr[i].type OF
    | T.HEIGHT: h := PicObj.attr[i].val.f; INC(hset)
    | T.WIDTH: w := PicObj.attr[i].val.f
    | T.WITHTOK: with := PicObj.attr[i].val.i
    | PicSym.Invis: invis := PicSym.Invis
    | T.AT: At(PicObj.attr[i].val.o); INC(at)
    | T.TEXTATTR:
      sub := PicObj.attr[i].sub;
      IF PicObj.attr[i].val.p = NIL THEN
        (* an isolated modifier, of the last string *)
        IF PicObj.ntext > 0 THEN PicObj.text[PicObj.ntext - 1].type := sub END
      ELSE
        PicObj.SaveText(sub, PicObj.attr[i].val.p); INC(nstr)
      END
    ELSE
    END
  END;
  IF hset = 0 THEN h := h * nstr END;
  IF with # 0 THEN
    xwith := 0; ywith := 0;
    With(with, w, h, xwith, ywith);
    PicObj.curx := PicObj.curx + xwith; PicObj.cury := PicObj.cury + ywith
  END;
  IF at = 0 THEN Advance(w / 2, h / 2) END;
  x0 := PicObj.curx - w / 2; y0 := PicObj.cury - h / 2;
  x1 := PicObj.curx + w / 2; y1 := PicObj.cury + h / 2;
  PicObj.Extreme(x0, y0); PicObj.Extreme(x1, y1);
  IF Debug() THEN
    S("Text h "); G(h); S(" w "); G(w); S(" at "); G(PicObj.curx); S(",");
    G(PicObj.cury); RoffOut.Ln
  END;
  p := PicObj.MakeNode(T.TEXT, 2);
  p.attr := invis; p.val[0] := F(w); p.val[1] := F(h);
  ToEdge(x0, y0, x1, y1);
  RETURN p
END Text;

(* troffgen: a line of troff, kept as a text *)
PROCEDURE Troff*(s: PicObj.Str): Object;
BEGIN
  PicObj.SaveText(PicSym.Center, s);
  RETURN PicObj.MakeNode(T.TROFF, 0)
END Troff;

(* leftthing("["): a block begun, in a new frame *)
PROCEDURE LeftBracket*(): Object;
VAR p: Object; n: INTEGER;
BEGIN
  n := PicSym.nstack;
  IF n >= PicSym.NBrack THEN PicInput.Fatal("[...] nested too deep") END;
  PicSym.stack[n].x := PicObj.curx; PicSym.stack[n].y := PicObj.cury;
  PicSym.stack[n].hvmode := PicObj.hvmode;
  PicObj.curx := 0; PicObj.cury := 0;
  PicSym.stack[n].xmin := PicObj.xmin; PicSym.stack[n].xmax := PicObj.xmax;
  PicSym.stack[n].ymin := PicObj.ymin; PicSym.stack[n].ymax := PicObj.ymax;
  INC(PicSym.nstack);
  PicObj.xmin := 30000; PicObj.ymin := 30000; PicObj.xmax := -30000; PicObj.ymax := -30000;
  p := PicObj.MakeNode(T.BLOCK, 7);
  p.val[4] := PicObj.nobj;  (* the first object in it *)
  RETURN p
END LeftBracket;

(* leftthing("{"): a group begun *)
PROCEDURE LeftBrace*;
BEGIN
  IF nbstack >= PicSym.NBrack THEN PicInput.Fatal("{...} nested too deep") END;
  bracestack[nbstack].x := PicObj.curx; bracestack[nbstack].y := PicObj.cury;
  bracestack[nbstack].hvmode := PicObj.hvmode;
  INC(nbstack)
END LeftBrace;

(* rightthing("}"): back where the group began *)
PROCEDURE RightBrace*;
VAR q: Object;
BEGIN
  DEC(nbstack);
  PicObj.curx := bracestack[nbstack].x; PicObj.cury := bracestack[nbstack].y;
  PicObj.hvmode := bracestack[nbstack].hvmode;
  q := PicObj.MakeNode(T.MOVE, 0);
  IF Debug() THEN
    S("M "); G(PicObj.curx); S(" "); G(PicObj.cury); RoffOut.Ln
  END
END RightBrace;

(* rightthing("]"): the block p ended, its extent in its own
   coordinates kept in it for blockgen *)
PROCEDURE RightBracket*(p: Object): Object;
VAR q: Object; n: INTEGER;
BEGIN
  DEC(PicSym.nstack); n := PicSym.nstack;
  PicObj.curx := PicSym.stack[n].x; PicObj.cury := PicSym.stack[n].y;
  PicObj.hvmode := PicSym.stack[n].hvmode;
  q := PicObj.MakeNode(T.BLOCKEND, 7);
  q.val[4] := p.nobj + 1;  (* back to the first object in it *)
  p.val[5] := q.nobj - 1;  (* on to its last *)
  IF PicObj.xmin > PicObj.xmax THEN PicObj.xmin := PicObj.xmax END;
  IF PicObj.ymin > PicObj.ymax THEN PicObj.ymin := PicObj.ymax END;
  p.val[0] := F(PicObj.xmin); p.val[1] := F(PicObj.ymin);
  p.val[2] := F(PicObj.xmax); p.val[3] := F(PicObj.ymax);
  p.symtab := PicSym.stack[n + 1].symtab; q.symtab := p.symtab;
  PicObj.xmin := PicSym.stack[n].xmin; PicObj.ymin := PicSym.stack[n].ymin;
  PicObj.xmax := PicSym.stack[n].xmax; PicObj.ymax := PicSym.stack[n].ymax;
  RETURN q
END RightBracket;

(* blockadj: the objects in block p moved with it *)
PROCEDURE BlockAdj(p: Object);
VAR ddx, ddy: LONGREAL; n, lev: INTEGER;
BEGIN
  ddx := LONG(p.x) - p.val[2]; ddy := LONG(p.y) - p.val[3];
  n := p.nobj + 1;
  IF Debug() THEN S("into blockadj: dx,dy="); G(ddx); S(","); G(ddy); RoffOut.Ln END;
  lev := 1;
  WHILE lev > 0 DO
    p := PicObj.objlist[n];
    IF p.type = T.BLOCK THEN INC(lev)
    ELSIF p.type = T.BLOCKEND THEN DEC(lev)
    END;
    IF Debug() THEN
      S("blockadj: type="); RoffOut.Int(p.type); S(" o_x,y="); G(p.x); S(","); G(p.y);
      S(";")
    END;
    p.x := F(p.x + ddx); p.y := F(p.y + ddy);
    IF Debug() THEN S(" becomes "); G(p.x); S(","); G(p.y); RoffOut.Ln END;
    CASE p.type OF
    | T.LINE, T.ARROW, T.SPLINE:
      p.val[0] := F(p.val[0] + ddx); p.val[1] := F(p.val[1] + ddy)
    | T.ARC:
      p.val[0] := F(p.val[0] + ddx); p.val[1] := F(p.val[1] + ddy);
      p.val[2] := F(p.val[2] + ddx); p.val[3] := F(p.val[3] + ddy)
    ELSE
    END;
    INC(n)
  END
END BlockAdj;

(* blockgen: block p, ended by q, placed *)
PROCEDURE Block*(p, q: Object): Object;
VAR i, invis, at, with: INTEGER; h, w, xwith, ywith, x0, y0, x1, y1, cx, cy: LONGREAL;
  ppos: Object;
BEGIN
  invis := 0; at := 0; with := 0; xwith := 0; ywith := 0;
  w := RoffReals.Single(p.val[2] - p.val[0]);
  h := RoffReals.Single(p.val[3] - p.val[1]);
  (* the centre, in the block's own coordinates *)
  cx := RoffReals.Single((p.val[2] + p.val[0]) / 2);
  cy := RoffReals.Single((p.val[3] + p.val[1]) / 2);
  IF Debug() THEN S("cx,cy="); G(cx); S(","); G(cy); RoffOut.Ln END;
  FOR i := 0 TO PicObj.nattr - 1 DO
    CASE PicObj.attr[i].type OF
    | T.HEIGHT: h := PicObj.attr[i].val.f
    | T.WIDTH: w := PicObj.attr[i].val.f
    | T.WITHTOK: with := PicObj.attr[i].val.i
    | T.PLACE:
      (* "with .X at" a place inside it *)
      ppos := PicObj.Safe(PicObj.attr[i].val.o);
      xwith := cx - ppos.x; ywith := cy - ppos.y; with := T.PLACE
    | T.AT, T.FROM: At(PicObj.attr[i].val.o); INC(at)
    | PicSym.Invis: invis := PicSym.Invis
    | T.TEXTATTR: PicObj.SaveText(PicObj.attr[i].sub, PicObj.attr[i].val.p)
    ELSE
    END
  END;
  IF with # 0 THEN
    With(with, w, h, xwith, ywith);
    PicObj.curx := PicObj.curx + xwith; PicObj.cury := PicObj.cury + ywith
  END;
  IF at = 0 THEN Advance(w / 2, h / 2) END;
  x0 := PicObj.curx - w / 2; y0 := PicObj.cury - h / 2;
  x1 := PicObj.curx + w / 2; y1 := PicObj.cury + h / 2;
  PicObj.Extreme(x0, y0); PicObj.Extreme(x1, y1);
  p.x := F(PicObj.curx); p.y := F(PicObj.cury);
  p.nt1 := PicObj.ntext1; p.nt2 := PicObj.ntext; PicObj.ntext1 := PicObj.ntext;
  p.val[0] := F(w); p.val[1] := F(h); p.val[2] := F(cx); p.val[3] := F(cy);
  p.val[5] := q.nobj - 1;  (* the last object in it *)
  p.ddval := 0; p.attr := invis;
  IF Debug() THEN
    S("[] "); G(x0); S(" "); G(y0); S(" "); G(x1); S(" "); G(y1); S(" at ");
    G(PicObj.curx); S(" "); G(PicObj.cury); S(", h="); G(h); S(", w="); G(w);
    RoffOut.Ln
  END;
  ToEdge(x0, y0, x1, y1);
  FOR i := 0 TO 5 DO q.val[i] := p.val[i] END;
  PicSym.stack[PicSym.nstack + 1].symtab := NIL;  (* its names not found again *)
  BlockAdj(p);
  RETURN p
END Block;

PROCEDURE Init;
BEGIN
  boxPrevH := HT; boxPrevW := WID;
  rad[0] := HT2; rad[1] := WID2; rad2[0] := HT2; rad2[1] := HT2;
  linePrevDx := HT; linePrevDy := 0;
  movePrevDx := 0; movePrevDy := 0;
  nbstack := 0;
  xtab[0] := 1; xtab[1] := 0; xtab[2] := -1; xtab[3] := 0;
  ytab[0] := 0; ytab[1] := 1; ytab[2] := 0; ytab[3] := -1;
  dtox[0, 0] := 1; dtox[0, 1] := -1; dtox[0, 2] := -1; dtox[0, 3] := 1;
  dtox[1, 0] := 1; dtox[1, 1] := 1; dtox[1, 2] := -1; dtox[1, 3] := -1;
  dtoy[0, 0] := 1; dtoy[0, 1] := 1; dtoy[0, 2] := -1; dtoy[0, 3] := -1;
  dtoy[1, 0] := -1; dtoy[1, 1] := 1; dtoy[1, 2] := 1; dtoy[1, 3] := -1;
  dctrx[0, 0] := 0; dctrx[0, 1] := -1; dctrx[0, 2] := 0; dctrx[0, 3] := 1;
  dctrx[1, 0] := 0; dctrx[1, 1] := 1; dctrx[1, 2] := 0; dctrx[1, 3] := -1;
  dctry[0, 0] := 1; dctry[0, 1] := 0; dctry[0, 2] := -1; dctry[0, 3] := 0;
  dctry[1, 0] := -1; dctry[1, 1] := 0; dctry[1, 2] := 1; dctry[1, 3] := 0;
  nexthv[0, 0] := PicObj.UDir; nexthv[0, 1] := PicObj.LDir;
  nexthv[0, 2] := PicObj.DDir; nexthv[0, 3] := PicObj.RDir;
  nexthv[1, 0] := PicObj.DDir; nexthv[1, 1] := PicObj.RDir;
  nexthv[1, 2] := PicObj.UDir; nexthv[1, 3] := PicObj.LDir;
  NEW(dx, 500); NEW(dy, 500)
END Init;

BEGIN
  Init
END PicGen.
