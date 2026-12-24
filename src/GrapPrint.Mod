MODULE GrapPrint;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* GrapPrint: a graph's end: its coordinate systems' scales, its frame
   and automatic ticks written before the rest of its pic, and the
   state reset for the next statement and the next graph.

   Ported from heirloom-doctools' grap/print.c (print, endstat, graph,
   reset and setup's part of it; opentemp is GrapOut's Clear), at
   2e9b0c6, under its licence, the Lucent Public License 1.02
   (LICENSE.d/LUCENT.LICENSE). Its header:

	Changes by Gunnar Ritter, Freiburg i. Br., Germany, October 2005.

	Derived from Plan 9 v4 /sys/src/cmd/grap/

	Copyright (C) 2003, Lucent Technologies Inc. and others.
	All Rights Reserved.

	Distributed under the terms of the Lucent Public License Version 1.02.

	Sccsid @(#)print.c	1.3 (gritter) 10/18/05

   What the C does, which this keeps:
   - A graph's pic is kept until its end, then written after the
     scales, frame and ticks it needs, which only then are known; it
     is written between "Name: [" and "] pos", the name and position
     of its "graph" statement ("Graph" and nothing if none).
   - The frame's height and width, unless given, are the variables
     "frameht" and "framewid" when a graph is written; once set, they
     are kept by the next "graph" in the same ".G1".
   - The position is kept to 199 bytes.

   What it fixes (decision 11):
   - A graph's name of 50 bytes or more was copied past the end of
     the C's buffer: here it is kept whole.
   - Under -d the C wrote the graph straight to standard output, then
     closed it on the graph's end: here the graph is written straight
     out, and standard output kept open (the user's #5a of
     2026-12-14). *)

IMPORT RoffStrings, RoffReals, GrapSym, GrapInput, GrapOut, GrapTables,
  GrapMath, GrapAttr, GrapPlot, GrapTicks, GrapMain;

CONST
  TickLen = 0.1D0;  (* TICKLEN *)
  PosMax = 199;  (* graphpos's, less its NUL *)

TYPE
  Str = RoffStrings.String;

VAR
  graphname, graphpos: Str;

PROCEDURE ["C", "pow"] CPow(x, y: LONGREAL): LONGREAL;

PROCEDURE Fatal(fmt-: ARRAY OF CHAR; x: LONGREAL);
VAR m: Str;
BEGIN
  m := GrapAttr.Fmt1(fmt, x); GrapInput.Fatal(m^)
END Fatal;

(* a coordinate system's definitions of its scales *)
PROCEDURE Scales(p: GrapSym.Obj; margin: LONGREAL; VAR dfp: GrapSym.Obj);
VAR pt, pt1: GrapSym.Point; dx, dy, xfac, yfac: LONGREAL;

  PROCEDURE Axis(min, fac, d: LONGREAL; arg: CHAR);
  BEGIN
    IF d > 0 THEN
      GrapOut.String("(($"); GrapOut.Char(arg); GrapOut.String(")-(");
      GrapOut.G(min); GrapOut.String("))*"); GrapOut.G(fac)
    ELSE GrapOut.G(fac)
    END
  END Axis;

BEGIN
  pt := p.pt; pt1 := p.pt1;
  GrapOut.Char(09X); GrapOut.String("# "); GrapOut.String(p.name^);
  GrapOut.Char(" "); GrapOut.G(pt.x); GrapOut.String(" .. "); GrapOut.G(pt1.x);
  GrapOut.String(", "); GrapOut.G(pt.y); GrapOut.String(" .. ");
  GrapOut.G(pt1.y); GrapOut.Ln;
  IF ODD(p.log) THEN
    IF pt.x <= 0 THEN Fatal("can't take log of x coord %g", pt.x) END;
    pt.x := GrapMath.LogIt(pt.x); pt1.x := GrapMath.LogIt(pt1.x)
  END;
  IF ODD(p.log DIV 2) THEN
    IF pt.y <= 0 THEN Fatal("can't take log of y coord %g", pt.y) END;
    pt.y := GrapMath.LogIt(pt.y); pt1.y := GrapMath.LogIt(pt1.y)
  END;
  IF ~ODD(p.coord) THEN
    dx := RoffReals.Double(pt1.x - pt.x);
    pt.x := RoffReals.Double(pt.x - RoffReals.Double(margin * dx));
    pt1.x := RoffReals.Double(pt1.x + RoffReals.Double(margin * dx))
  END;
  IF ~ODD(p.coord DIV 2) THEN
    dy := RoffReals.Double(pt1.y - pt.y);
    pt.y := RoffReals.Double(pt.y - RoffReals.Double(margin * dy));
    pt1.y := RoffReals.Double(pt1.y + RoffReals.Double(margin * dy))
  END;
  IF (GrapTicks.autoticks # 0) & (p.name^ = GrapPlot.dflt.s^) THEN
    p.pt := pt; p.pt1 := pt1;
    IF ODD(p.log) THEN
      p.pt.x := CPow(10.0D0, pt.x); p.pt1.x := CPow(10.0D0, pt1.x)
    END;
    IF ODD(p.log DIV 2) THEN
      p.pt.y := CPow(10.0D0, pt.y); p.pt1.y := CPow(10.0D0, pt1.y)
    END;
    dfp := GrapTicks.SetAuto()
  END;
  dx := RoffReals.Double(pt1.x - pt.x);
  dy := RoffReals.Double(pt1.y - pt.y);
  IF dx > 0 THEN xfac := RoffReals.Double(GrapTicks.frameWid / dx)
  ELSE xfac := RoffReals.Double(GrapTicks.frameWid / 2)
  END;
  IF dy > 0 THEN yfac := RoffReals.Double(GrapTicks.frameHt / dy)
  ELSE yfac := RoffReals.Double(GrapTicks.frameHt / 2)
  END;
  GrapOut.String("define xy_"); GrapOut.String(p.name^); GrapOut.String(" @ ");
  GrapOut.Char(09X); Axis(pt.x, xfac, dx, "1"); GrapOut.String(", ");
  Axis(pt.y, yfac, dy, "2"); GrapOut.String(" @"); GrapOut.Ln;
  GrapOut.String("define x_"); GrapOut.String(p.name^); GrapOut.String(" @ ");
  GrapOut.Char(09X); Axis(pt.x, xfac, dx, "1"); GrapOut.String(" @");
  GrapOut.Ln;
  GrapOut.String("define y_"); GrapOut.String(p.name^); GrapOut.String(" @ ");
  GrapOut.Char(09X); Axis(pt.y, yfac, dy, "1"); GrapOut.String(" @");
  GrapOut.Ln
END Scales;

(* print: the graph written, its scales, frame and ticks first *)
PROCEDURE Print;
VAR p, dfp: GrapSym.Obj; margin: LONGREAL; direct: BOOLEAN;
  b: GrapAttr.Buf; s: Str;
BEGIN
  direct := GrapOut.direct; GrapOut.direct := TRUE;
  p := GrapSym.Lookup("margin", FALSE);
  IF p # NIL THEN GrapPlot.margin := p.fval END;
  margin := GrapPlot.margin;
  IF GrapTicks.frameHt < 0 THEN
    GrapTicks.frameHt := GrapSym.GetVar(GrapSym.Lookup("frameht", FALSE))
  END;
  IF GrapTicks.frameWid < 0 THEN
    GrapTicks.frameWid := GrapSym.GetVar(GrapSym.Lookup("framewid", FALSE))
  END;
  dfp := NIL;
  p := GrapSym.objlist;
  WHILE p # NIL DO
    IF GrapSym.dbg THEN
      GrapAttr.Clear(b); GrapAttr.Add(b, "print: name = <");
      GrapAttr.Add(b, p.name^); GrapAttr.Add(b, ">, type = ");
      GrapAttr.AddInt(b, p.type); GrapAttr.AddChar(b, 0AX);
      s := GrapAttr.Text(b, MAX(LONGINT)); GrapAttr.Trace(s^)
    END;
    IF p.type = GrapTables.NAME THEN Scales(p, margin, dfp) END;
    p := p.next
  END;
  IF GrapMain.codegen THEN GrapTicks.Frame END;
  IF GrapMain.codegen & (GrapTicks.autoticks # 0) & (dfp # NIL) THEN
    GrapTicks.DoAutoTicks(dfp)
  END;
  GrapOut.direct := direct;
  GrapOut.Copy
END Print;

(* endstat: the state of a statement forgotten after it *)
PROCEDURE EndStat*;
BEGIN
  GrapAttr.just := 0; GrapAttr.sizeop := 0;
  GrapAttr.labUp := 0; GrapAttr.labRt := 0;
  GrapAttr.sizexpr := 0; GrapAttr.nnum := 0;
  GrapTicks.EndStat;
  GrapMain.ticklen := TickLen
END EndStat;

(* reset: done at each "graph" statement *)
PROCEDURE Reset;
BEGIN
  GrapPlot.Reset; GrapTicks.Reset; GrapSym.Reset
END Reset;

PROCEDURE IsUpper(c: CHAR): BOOLEAN;
BEGIN
  RETURN (c >= "A") & (c <= "Z")
END IsUpper;

(* graph: the graph so far written, if any, and the next begun, named
   and placed by s (NIL at the end of the ".G1") *)
PROCEDURE Graph*(s: Str);
VAR i, j: LONGINT; b: GrapAttr.Buf; t: Str;
BEGIN
  IF GrapMain.codegen THEN
    GrapOut.direct := TRUE;  (* fprintf(stdout, ...) *)
    GrapOut.String(graphname^); GrapOut.String(": ["); GrapOut.Ln;
    GrapOut.direct := GrapSym.dbg;
    Print;
    GrapOut.direct := TRUE;
    GrapOut.Ln; GrapOut.String("] "); GrapOut.String(graphpos^); GrapOut.Ln;
    GrapOut.direct := GrapSym.dbg;
    Reset;
    (* The frame's size begins again with the next graph, as in Ted
       Faber's grap, which makes a new frame at a graph statement after
       a graph drawn (the user's #3b of Phase 12.1, chunk 2,
       2026-12-14). The C reset it only at .G1, so a frame ht given in
       one graph carried over into the next of the same .G1. *)
    GrapTicks.frameHt := -1; GrapTicks.frameWid := -1
  END;
  IF s # NIL THEN
    IF GrapSym.dbg THEN
      GrapAttr.Clear(b); GrapAttr.Add(b, "into graph with <");
      GrapAttr.Add(b, s^); GrapAttr.Add(b, ">"); GrapAttr.AddChar(b, 0AX);
      t := GrapAttr.Text(b, MAX(LONGINT)); GrapAttr.Trace(t^)
    END;
    GrapOut.Clear;
    i := 0;
    WHILE (s[i] = " ") OR (s[i] = 09X) DO INC(i) END;
    IF s[i] = 0X THEN GrapInput.Warning("no name on graph statement") END;
    IF ~IsUpper(s[i]) THEN
      t := RoffStrings.Sub(s^, i, RoffStrings.Length(s^) - i);
      GrapAttr.Clear(b); GrapAttr.Add(b, "graph name "); GrapAttr.Add(b, t^);
      GrapAttr.Add(b, " must be capitalized");
      t := GrapAttr.Text(b, MAX(LONGINT)); GrapInput.Warning(t^)
    END;
    j := i;
    WHILE (s[j] # " ") & (s[j] # 09X) & (s[j] # 0X) DO INC(j) END;
    graphname := RoffStrings.Sub(s^, i, j - i);
    i := RoffStrings.Length(s^) - j;
    IF i > PosMax THEN i := PosMax END;
    graphpos := RoffStrings.Sub(s^, j, i);
    IF GrapSym.dbg THEN
      GrapAttr.Clear(b); GrapAttr.Add(b, "graphname = <");
      GrapAttr.Add(b, graphname^); GrapAttr.Add(b, ">, graphpos = <");
      GrapAttr.Add(b, graphpos^); GrapAttr.Add(b, ">"); GrapAttr.AddChar(b, 0AX);
      t := GrapAttr.Text(b, MAX(LONGINT)); GrapAttr.Trace(t^)
    END
  END
END Graph;

(* setup's part, at each ".G1": GrapMain's newGraph *)
PROCEDURE NewGraph;
BEGIN
  GrapPlot.Reset; GrapTicks.Reset;
  GrapTicks.frameHt := -1; GrapTicks.frameWid := -1;
  graphname := RoffStrings.New("Graph"); graphpos := RoffStrings.New("")
END NewGraph;

BEGIN
  graphname := RoffStrings.New("Graph"); graphpos := RoffStrings.New("");
  GrapMain.newGraph := NewGraph
END GrapPrint.
