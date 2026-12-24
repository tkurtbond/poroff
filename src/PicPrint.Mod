MODULE PicPrint;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* PicPrint: a picture's objects written as troff: its lines, boxes,
   circles, ellipses, arcs and splines as "\D" drawings, its text as
   labels, and the ".PS" and ".PE" lines about them.

   Ported from heirloom-doctools' pic/print.c and pltroff.c at
   2e9b0c6, under their licence, the Lucent Public License 1.02
   (LICENSE.d/LUCENT.LICENSE). Their header:

	Changes by Gunnar Ritter, Freiburg i. Br., Germany, October 2005.

	Derived from Plan 9 v4 /sys/src/cmd/pic/

	Copyright (C) 2003, Lucent Technologies Inc. and others.
	All Rights Reserved.

	Distributed under the terms of the Lucent Public License Version 1.02.

	Sccsid @(#)print.c	1.3 (gritter) 10/18/05
	Sccsid @(#)pltroff.c	1.3 (gritter) 2/8/06

   What the C does, which this keeps:
   - The point the output is at (hpos, vpos, and htrue, vtrue where
     troff really is) carries from one picture to the next, as do the
     dotted line's spacing and the fill's gray.
   - An object's values are floats: arithmetic on two of them is done
     in float (RoffReals.Single), on a float and a double in double.

   What it fixes (decision 11):
   - A picture with no ".PE" (its end given up) had no PEstring to
     write; here it is ".PE".

   What it changes (the user's #3b of 2026-12-13):
   - A dashed line short enough to be one dash closes troff's
     ".el \{\", which the C returned before closing (dotline). *)

IMPORT RoffOut, RoffDiag, RoffReals, RoffStrings, PicSym, PicInput, PicObj,
  PicMath, T := PicTables;

CONST
  PI = 3.1415926535897932384626433832795028841971693993751D0;
  textshift = "\v'.2m'";  (* text is moved this far down *)

TYPE
  Object = PicObj.Object;
  Str = RoffStrings.String;

VAR
  deltx*, delty*: LONGREAL;  (* the picture's width and height, inches *)
  xscale, yscale: LONGREAL;
  hpos, vpos: LONGREAL;  (* where the output is, 0 the page's top *)
  htrue, vtrue: LONGREAL;  (* where troff really is *)
  X0, Y0, X1, Y1: LONGREAL;  (* the input's bottom left and top right *)
  prevval: LONGREAL;  (* dotline's spacing *)
  lastgray: LONGREAL;  (* fillstart's gray *)

PROCEDURE Debug(): BOOLEAN;
BEGIN
  RETURN PicInput.dbg # 0
END Debug;

PROCEDURE S(s-: ARRAY OF CHAR);
BEGIN
  RoffOut.String(s)
END S;

PROCEDURE G(x: LONGREAL);
BEGIN
  PicObj.OutG(x)
END G;

(* x as "%.3fi" *)
PROCEDURE I(x: LONGREAL);
BEGIN
  PicObj.OutF(x, 3); RoffOut.Char("i")
END I;

(* x as "%g", in a message *)
PROCEDURE DiagG(x: LONGREAL);
VAR s: ARRAY 400 OF CHAR;
BEGIN
  RoffReals.G(x, s); RoffDiag.String(s)
END DiagG;

(* The conversions round to double, as the C's double variables do:
   the x87 on i386 keeps more, and then a line's dv = v1 - vpos, with
   vpos stored, is not 0 where it should be (Cont). *)
PROCEDURE XConv(x: LONGREAL): LONGREAL;  (* xconv *)
BEGIN
  RETURN RoffReals.Double((x - X0) * xscale)
END XConv;

PROCEDURE XSc(x: LONGREAL): LONGREAL;  (* xsc: scaled only *)
BEGIN
  RETURN RoffReals.Double(x * xscale)
END XSc;

PROCEDURE YConv(y: LONGREAL): LONGREAL;  (* yconv *)
BEGIN
  RETURN RoffReals.Double((Y1 - y) * yscale)
END YConv;

PROCEDURE YSc(y: LONGREAL): LONGREAL;  (* ysc *)
BEGIN
  RETURN RoffReals.Double(y * yscale)
END YSc;

(* space: the input's limits *)
PROCEDURE Space(x0, y0, x1, y1: LONGREAL);
BEGIN
  X0 := x0; Y0 := y0; X1 := x1; Y1 := y1;
  IF deltx = 0 THEN xscale := 1 ELSE xscale := deltx / (X1 - X0) END;
  IF delty = 0 THEN yscale := 1 ELSE yscale := delty / (Y1 - Y0) END
END Space;

(* openpl: the picture begun, its ".PS" line written with its height
   and width; rest is what followed ".PS" on the input's line, with
   its newline *)
PROCEDURE Open*(rest-: ARRAY OF CHAR);
VAR maxw, maxh, ratio, odeltx, odelty: LONGREAL;
BEGIN
  ratio := 1; odeltx := deltx; odelty := delty;
  hpos := 0; vpos := 0;
  maxw := PicInput.GetFval("maxpswid");
  maxh := PicInput.GetFval("maxpsht");
  IF deltx > maxw THEN  (* shrunk across *)
    ratio := maxw / deltx; deltx := deltx * ratio; delty := delty * ratio
  END;
  IF delty > maxh THEN  (* shrunk down *)
    ratio := maxh / delty; deltx := deltx * ratio; delty := delty * ratio
  END;
  IF ratio # 1 THEN
    RoffOut.Flush;
    RoffDiag.Begin; DiagG(odeltx); RoffDiag.String(" X "); DiagG(odelty);
    RoffDiag.String(" picture shrunk to "); DiagG(deltx);
    RoffDiag.String(" X "); DiagG(delty); RoffDiag.Ln; RoffDiag.End
  END;
  Space(PicObj.xmin, PicObj.ymin, PicObj.xmax, PicObj.ymax);
  S('.\" '); G(PicObj.xmin); S(" "); G(PicObj.ymin); S(" ");
  G(PicObj.xmax); S(" "); G(PicObj.ymax); RoffOut.Ln;
  S('.\" '); I(XConv(PicObj.xmin)); S(" "); I(YConv(PicObj.ymin)); S(" ");
  I(XConv(PicObj.xmax)); S(" "); I(YConv(PicObj.ymax)); RoffOut.Ln;
  S(".nr 00 \n(.u"); RoffOut.Ln;
  S(".nf"); RoffOut.Ln;
  S(".PS "); I(YConv(PicObj.ymin)); S(" "); I(XConv(PicObj.xmax)); S(" ");
  S(rest)
END Open;

PROCEDURE HGoto(n: LONGREAL);
BEGIN
  hpos := n
END HGoto;

PROCEDURE VGoto(n: LONGREAL);
BEGIN
  vpos := n
END VGoto;

(* move: to x, y, the input's coordinates *)
PROCEDURE Move(x, y: LONGREAL);
BEGIN
  HGoto(XConv(x)); VGoto(YConv(y))
END Move;

(* movehv: to h, v, the output's *)
PROCEDURE MoveHV(h, v: LONGREAL);
BEGIN
  HGoto(h); VGoto(v)
END MoveHV;

(* closepl: the picture ended, with its ".PE" or ".PF" line *)
PROCEDURE Close*(peLine: Str);
VAR i: LONGINT;
BEGIN
  IF peLine = NIL THEN peLine := RoffStrings.New(".PE") END;
  S(".if n .do"); RoffOut.Ln;
  MoveHV(0, 0);  (* back where it began *)
  i := 0;
  WHILE (peLine[i] # 0X) & (peLine[i] # "F") DO INC(i) END;
  IF peLine[i] # "F" THEN
    S(".sp 1+"); I(YConv(PicObj.ymin)); RoffOut.Ln
  END;
  S(peLine^); RoffOut.Ln;
  S(".if \n(00 .fi"); RoffOut.Ln
END Close;

(* hvflush: troff moved to where the output is *)
PROCEDURE HVFlush;
BEGIN
  IF ABS(hpos - htrue) >= 0.0005D0 THEN
    S("\h'"); I(hpos - htrue); S("'"); htrue := hpos
  END;
  IF ABS(vpos - vtrue) >= 0.0005D0 THEN
    S("\v'"); I(vpos - vtrue); S("'"); vtrue := vpos
  END
END HVFlush;

(* flyback: back to the top left, where the picture began *)
PROCEDURE FlyBack;
BEGIN
  S(".sp -1"); RoffOut.Ln;
  htrue := 0; vtrue := 0
END FlyBack;

(* troff: s written as it is *)
PROCEDURE Troff(s: Str);
BEGIN
  PicObj.OutS(s); RoffOut.Ln
END Troff;

(* label: text s, of type t, nh half lines up *)
PROCEDURE Label(s: Str; t, nh: INTEGER);
VAR quote: BOOLEAN; i: LONGINT;
BEGIN
  IF s = NIL THEN RETURN END;
  HVFlush;
  IF Debug() THEN
    S("label: "); S(s^); S(" "); PicObj.OutOctal(t); S(" "); RoffOut.Int(nh);
    RoffOut.Ln
  END;
  S(textshift);
  IF ODD(t DIV PicSym.Above) THEN INC(nh)
  ELSIF ODD(t DIV PicSym.Below) THEN DEC(nh)
  END;
  IF nh # 0 THEN S("\v'"); RoffOut.Int(-nh); S("u*\n(.vu/2u'") END;
  (* a quote in the text can't be in quotes *)
  quote := FALSE; i := 0;
  WHILE (s[i] # 0X) & ~quote DO quote := s[i] = "'"; INC(i) END;
  IF ODD(t DIV PicSym.LJust) THEN S(s^)
  ELSIF ODD(t DIV PicSym.RJust) THEN
    IF quote THEN S("\h\(ts-\w\(ts"); S(s^); S("\(tsu\(ts"); S(s^)
    ELSE S("\h'-\w'"); S(s^); S("'u'"); S(s^)
    END
  ELSE  (* centred *)
    IF quote THEN S("\h\(ts-\w\(ts"); S(s^); S("\(tsu/2u\(ts"); S(s^)
    ELSE S("\h'-\w'"); S(s^); S("'u/2u'"); S(s^)
    END
  END;
  RoffOut.Ln;
  FlyBack
END Label;

(* cont: a line on from here to x, y *)
PROCEDURE Cont(x, y: LONGREAL);
VAR h1, v1, dh, dv: LONGREAL; rh: BOOLEAN;
BEGIN
  h1 := XConv(x); v1 := YConv(y);
  dh := h1 - hpos; dv := v1 - vpos;
  (* a line to the right is drawn from its right end, leftward *)
  rh := (dh > 0) & (dv = 0);
  IF rh THEN Move(x, y); dh := -dh END;
  HVFlush;
  S("\D'l"); I(dh); S(" "); I(dv); S("'"); RoffOut.Ln;
  IF rh THEN Move(x, y) END;
  FlyBack;
  hpos := h1; vpos := v1
END Cont;

PROCEDURE Line(x0, y0, x1, y1: LONGREAL);
BEGIN
  Move(x0, y0); Cont(x1, y1)
END Line;

(* arrow: an arrowhead with no shaft, at x1, y1, pointing away from
   x0, y0, turned by ang, of nhead lines *)
PROCEDURE Arrow(x0, y0, x1, y1, w, h, ang: LONGREAL; nhead: INTEGER);
VAR alpha, rot, drot, hyp, dx, dy: LONGREAL; i: INTEGER;
BEGIN
  rot := PicMath.Atan2(w / 2, h);
  hyp := PicMath.Root(w / 2 * w / 2 + h * h);
  alpha := PicMath.Atan2(y1 - y0, x1 - x0) + ang;
  IF nhead < 2 THEN nhead := 2 END;
  IF Debug() THEN
    S("rot="); G(rot); S(", hyp="); G(hyp); S(", alpha="); G(alpha); RoffOut.Ln
  END;
  S(".if t \{\"); RoffOut.Ln;
  FOR i := nhead - 1 TO 0 BY -1 DO
    drot := 2 * rot / (nhead - 1) * i;
    dx := hyp * PicMath.Cos(alpha + PI - rot + drot);
    dy := hyp * PicMath.Sin(alpha + PI - rot + drot);
    IF Debug() THEN S("dx,dy = "); G(dx); S(","); G(dy); RoffOut.Ln END;
    Line(x1 + dx, y1 + dy, x1, y1)
  END;
  S(".\}"); RoffOut.Ln
END Arrow;

(* fillstart: dpost's "BeginObject", with gray v *)
PROCEDURE FillStart(v: LONGREAL);
BEGIN
  HVFlush;
  S("\X'BeginObject "); G(v); S(" setgray'"); RoffOut.Ln;
  lastgray := v;
  FlyBack
END FillStart;

PROCEDURE FillEnd(vis: BOOLEAN);
BEGIN
  HVFlush;
  S("\X'EndObject gsave eofill grestore ");
  IF vis THEN G(0); S(" setgray stroke'") ELSE G(lastgray); S(" setgray '") END;
  RoffOut.Ln;
  lastgray := 0;
  FlyBack
END FillEnd;

PROCEDURE Box(x0, y0, x1, y1: LONGREAL);
BEGIN
  Move(x0, y0);
  Cont(x0, y1); Cont(x1, y1); Cont(x1, y0); Cont(x0, y0)
END Box;

PROCEDURE Circle(x, y, r: LONGREAL);
BEGIN
  Move(x - r, y);
  HVFlush;
  S("\D'c"); I(XSc(2 * r)); S("'"); RoffOut.Ln;
  FlyBack
END Circle;

(* spline: through n points from x, y, each p's next pair a step from
   the last *)
PROCEDURE Spline(x, y, n: LONGREAL; p: Object; at: INTEGER);
VAR i: INTEGER; dx, dy, xerr, yerr: LONGREAL;
BEGIN
  Move(x, y);
  HVFlush;
  xerr := 0; yerr := 0;
  S("\D'~");
  i := 0;
  WHILE i < 2 * n DO
    xerr := xerr + p.val[at + i]; dx := XSc(xerr); xerr := xerr - dx / xscale;
    yerr := yerr + p.val[at + i + 1]; dy := YSc(yerr);
    yerr := yerr - dy / yscale;
    S(" "); I(dx); S(" "); I(-dy);  (* the sign turned *)
    INC(i, 2)
  END;
  S("'"); RoffOut.Ln;
  FlyBack
END Spline;

PROCEDURE Ellipse(x, y, r1, r2: LONGREAL);
VAR ir1, ir2: LONGREAL;
BEGIN
  Move(x - r1, y);
  HVFlush;
  ir1 := XSc(r1); ir2 := YSc(r2);
  S("\D'e"); I(2 * ir1); S(" "); I(2 * ABS(ir2)); S("'"); RoffOut.Ln;
  FlyBack
END Ellipse;

(* arc: centred on x, y, from x0, y0 to x1, y1 *)
PROCEDURE Arc(x, y, x0, y0, x1, y1: LONGREAL);
BEGIN
  Move(x0, y0);
  HVFlush;
  S("\D'a"); I(XSc(x - x0)); S(" "); I(-YSc(y - y0)); S(" ");
  I(XSc(x1 - x)); S(" "); I(-YSc(y1 - y)); S("'"); RoffOut.Ln;
  FlyBack
END Arc;

(* dot: a small period, moved to sit at the point *)
PROCEDURE Dot;
BEGIN
  HVFlush;
  S("\&\f1\h'-.1m'\v'.03m'\s-3.\s+3\fP"); RoffOut.Ln;
  FlyBack
END Dot;

(* DOTLINE: dots every prevval along dx, dy from x0, y0 *)
PROCEDURE Dots(x0, y0, dx, dy: LONGREAL);
VAR i, numdots: INTEGER; a: LONGREAL;
BEGIN
  numdots := PicMath.Int(PicMath.Root(dx * dx + dy * dy) / prevval + 0.5D0);
  IF numdots > 0 THEN
    FOR i := 0 TO numdots DO
      a := i / numdots;
      Move(x0 + a * dx, y0 + a * dy);
      Dot
    END
  END
END Dots;

(* dotline: a dotted or dashed line, its dots or dashes ddval apart;
   a dashed one is dots in nroff *)
PROCEDURE DotLine(x0, y0, x1, y1: LONGREAL; ddtype: INTEGER; ddval: LONGREAL);
VAR i, numdots: INTEGER; a, b, dx, dy, d, dashsize, spacesize: LONGREAL;
BEGIN
  b := 0;
  IF ddval = 0 THEN ddval := prevval END;
  prevval := ddval;
  dx := x1 - x0; dy := y1 - y0;
  IF ODD(ddtype DIV PicSym.DotBit) THEN Dots(x0, y0, dx, dy)
  ELSIF ODD(ddtype DIV PicSym.DashBit) THEN
    S(".ie n \{\"); RoffOut.Ln;
    Dots(x0, y0, dx, dy);
    S(".\}"); RoffOut.Ln;
    S(".el \{\"); RoffOut.Ln;
    d := PicMath.Root(dx * dx + dy * dy);
    IF d <= 2 * prevval THEN
      (* a solid line, prevval kept, as the C; but ".el" closed, which
         the C left open, so troff took the rest of the picture into
         it (the user's #3b of 2026-12-13) *)
      Line(x0, y0, x1, y1); S(".\}"); RoffOut.Ln; RETURN
    END;
    numdots := PicMath.Int(d / (2 * prevval) + 1);  (* the ceiling *)
    dashsize := prevval;
    spacesize := (d - numdots * dashsize) / (numdots - 1);
    FOR i := 0 TO numdots - 2 DO
      a := i * (dashsize + spacesize) / d;
      b := a + dashsize / d;
      Line(x0 + a * dx, y0 + a * dy, x0 + b * dx, y0 + b * dy);
      a := b;
      b := a + spacesize / d;
      Move(x0 + a * dx, y0 + a * dy)
    END;
    Line(x0 + b * dx, y0 + b * dy, x1, y1);
    S(".\}"); RoffOut.Ln
  END;
  prevval := 0.05D0
END DotLine;

PROCEDURE DotBox(x0, y0, x1, y1: LONGREAL; ddtype: INTEGER; ddval: LONGREAL);
BEGIN
  DotLine(x0, y0, x1, y0, ddtype, ddval);
  DotLine(x1, y0, x1, y1, ddtype, ddval);
  DotLine(x1, y1, x0, y1, ddtype, ddval);
  DotLine(x0, y1, x0, y0, ddtype, ddval)
END DotBox;

(* dotext: p's text, its lines spaced about its centre *)
PROCEDURE DoText(p: Object);
VAR i, nhalf: INTEGER;
BEGIN
  nhalf := p.nt2 - p.nt1 - 1;
  FOR i := p.nt1 TO p.nt2 - 1 DO
    Label(PicObj.text[i].val, PicObj.text[i].type, nhalf);
    DEC(nhalf, 2)
  END
END DoText;

PROCEDURE IsHor(m: INTEGER): BOOLEAN;
BEGIN
  RETURN ~ODD(m)
END IsHor;

(* print: every object of the picture written *)
PROCEDURE Print*;
VAR i, j, k, m: INTEGER; fill, vis, invis, dashed: BOOLEAN; p: Object;
  x0, y0, x1, y1, ox, oy, dx, dy, ndx, ndy: LONGREAL;
BEGIN
  x1 := 0; y1 := 0;
  FOR i := 0 TO PicObj.nobj - 1 DO
    p := PicObj.objlist[i];
    ox := p.x; oy := p.y;
    (* an object with fewer values keeps the last one's *)
    IF p.count >= 1 THEN x1 := p.val[0] END;
    IF p.count >= 2 THEN y1 := p.val[1] END;
    m := p.mode;
    fill := ODD(p.attr DIV PicSym.FillBit);
    invis := ODD(p.attr DIV PicSym.Invis);
    vis := ~invis;
    dashed := ODD(p.attr DIV PicSym.DotBit) OR ODD(p.attr DIV PicSym.DashBit);
    CASE p.type OF
    | T.TROFF: Troff(PicObj.text[p.nt1].val)
    | T.BOX, T.BLOCK:
      x0 := ox - x1 / 2; y0 := oy - y1 / 2;
      x1 := ox + x1 / 2; y1 := oy + y1 / 2;
      IF fill THEN Move(x0, y0); FillStart(p.fillval) END;
      IF (p.type = T.BLOCK) OR invis & ~fill THEN  (* nothing drawn *)
      ELSIF dashed THEN DotBox(x0, y0, x1, y1, p.attr, p.ddval)
      ELSE Box(x0, y0, x1, y1)
      END;
      IF fill THEN FillEnd(vis) END;
      Move(ox, oy);
      DoText(p);
      IF IsHor(m) THEN
        IF m = PicObj.RDir THEN Move(x1, oy) ELSE Move(x0, oy) END
      ELSIF m = PicObj.DDir THEN Move(ox, y0)
      ELSE Move(ox, y1)
      END
    | T.BLOCKEND:
    | T.CIRCLE:
      IF fill THEN FillStart(p.fillval) END;
      IF vis OR fill THEN Circle(ox, oy, x1) END;
      IF fill THEN FillEnd(vis) END;
      Move(ox, oy);
      DoText(p);
      IF IsHor(m) THEN
        IF m = PicObj.RDir THEN Move(ox + x1, oy) ELSE Move(ox - x1, oy) END
      ELSIF m = PicObj.UDir THEN Move(ox, oy + x1)
      ELSE Move(ox, oy - x1)
      END
    | T.ELLIPSE:
      IF fill THEN FillStart(p.fillval) END;
      IF vis OR fill THEN Ellipse(ox, oy, x1, y1) END;
      IF fill THEN FillEnd(vis) END;
      Move(ox, oy);
      DoText(p);
      IF IsHor(m) THEN
        IF m = PicObj.RDir THEN Move(ox + x1, oy) ELSE Move(ox - x1, oy) END
      ELSIF m = PicObj.DDir THEN Move(ox, oy - y1)
      ELSE Move(ox, oy + y1)
      END
    | T.ARC:
      IF fill THEN Move(ox, oy); FillStart(p.fillval) END;
      IF ODD(p.attr DIV PicSym.Head1) THEN
        Arrow(x1 - (y1 - oy), y1 + (x1 - ox), x1, y1, p.val[4], p.val[5],
          RoffReals.Single(RoffReals.Single(p.val[5] / p.val[6]) / 2), p.nhead)
      END;
      IF invis & ~fill THEN
        Move(x1, y1)  (* the C: "probably wrong when it's cw" *)
      ELSE Arc(ox, oy, x1, y1, p.val[2], p.val[3])
      END;
      IF ODD(p.attr DIV PicSym.Head2) THEN
        Arrow(RoffReals.Single(p.val[2] + p.val[3]) - oy, p.val[3] - (p.val[2] - ox),
          p.val[2], p.val[3], p.val[4], p.val[5],
          RoffReals.Single(RoffReals.Single(-p.val[5] / p.val[6]) / 2), p.nhead)
      END;
      IF fill THEN FillEnd(vis) END;
      IF ODD(p.attr DIV PicSym.CwArc) THEN Move(x1, y1) END;  (* drawn backwards *)
      Move(ox, oy);
      DoText(p)
    | T.LINE, T.ARROW, T.SPLINE:
      IF fill THEN Move(ox, oy); FillStart(p.fillval) END;
      IF vis & ODD(p.attr DIV PicSym.Head1) THEN
        Arrow(ox + p.val[5], oy + p.val[6], ox, oy, p.val[2], p.val[3], 0, p.nhead)
      END;
      IF invis & ~fill THEN Move(x1, y1)
      ELSIF p.type = T.SPLINE THEN Spline(ox, oy, p.val[4], p, 5)
      ELSE
        dx := ox; dy := oy;
        k := 0; j := 5;
        WHILE k < p.val[4] DO
          ndx := dx + p.val[j]; ndy := dy + p.val[j + 1];
          IF dashed THEN DotLine(dx, dy, ndx, ndy, p.attr, p.ddval)
          ELSE Line(dx, dy, ndx, ndy)
          END;
          dx := ndx; dy := ndy;
          INC(k); INC(j, 2)
        END
      END;
      IF vis & ODD(p.attr DIV PicSym.Head2) THEN
        dx := ox; dy := oy;
        k := 0; j := 5;
        WHILE k < RoffReals.Single(p.val[4] - 1) DO
          dx := dx + p.val[j]; dy := dy + p.val[j + 1];
          INC(k); INC(j, 2)
        END;
        Arrow(dx, dy, x1, y1, p.val[2], p.val[3], 0, p.nhead)
      END;
      IF fill THEN FillEnd(vis) END;
      Move((ox + x1) / 2, (oy + y1) / 2);  (* the centre *)
      DoText(p)
    | T.MOVE: Move(ox, oy)
    | T.TEXT:
      Move(ox, oy);
      IF vis THEN DoText(p) END
    ELSE
    END
  END
END Print;

BEGIN
  deltx := 6; delty := 6;
  prevval := 0.05D0; lastgray := 0
END PicPrint.
