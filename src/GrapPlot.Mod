MODULE GrapPlot;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* GrapPlot: grap's coordinate systems and what is drawn in them:
   lines, circles, strings and numbers plotted, the lists of numbers,
   and the paths that draw and next make.

   Ported from heirloom-doctools' grap/coord.c and grap/plot.c, at
   2e9b0c6, under their licence, the Lucent Public License 1.02
   (LICENSE.d/LUCENT.LICENSE). Their header:

	Changes by Gunnar Ritter, Freiburg i. Br., Germany, October 2005.

	Derived from Plan 9 v4 /sys/src/cmd/grap/

	Copyright (C) 2003, Lucent Technologies Inc. and others.
	All Rights Reserved.

	Distributed under the terms of the Lucent Public License Version 1.02.

	Sccsid @(#)coord.c	1.3 (gritter) 10/18/05
	Sccsid @(#)plot.c	1.3 (gritter) 10/18/05

   What the C does, which this keeps:
   - The default coordinate system is "gg". A second "coord" of it in
     a graph makes a new one, "ggN", N the coords given in the graph,
     the default from then on, in later graphs too (the C's dflt_coord
     is never set back). Its name is kept in one buffer, which the
     current system's name shares when it was the default at the
     graph's start, so a third such coord renames both; Name is that
     buffer, shared as the C's pointers share it.
   - A point on a log axis is written as its log10, and one at or
     below 0 there is fatal.
   - A list of numbers is plotted at x the first, y each of the rest,
     with x counted (1, 2, ...) if only one number is given; each is
     the bullet "\(bu" unless "draw" gave the system a description,
     when it is the next point of its path, or gave it a string, when
     that string is the plotted mark, then and for every later list,
     in later graphs too, until another is given (the C's static
     spot).
   - xyname's text is at most 199 bytes, as its buffer holds. *)

IMPORT RoffStrings, GrapSym, GrapInput, GrapOut, GrapTables, GrapMath,
  GrapAttr;

CONST
  Margin* = 0.07D0;  (* MARGIN *)

TYPE
  Str = RoffStrings.String;
  Name* = POINTER TO NameDesc;
  NameDesc* = RECORD
    s*: Str
  END;

VAR
  dflt*, curr*: Name;  (* dflt_coord and curr_coord *)
  ggName: Name;  (* the C's literal "gg" *)
  coordBuf: Name;  (* coord's static buffer *)
  ncoord*: INTEGER;  (* coords given in this graph *)
  xcoord, ycoord: GrapSym.Point;  (* coord's x and y ranges *)
  xcflag, ycflag: BOOLEAN;
  logcoord: INTEGER;
  autoX*: INTEGER;  (* auto_x: the x of a list of one number *)
  margin*: LONGREAL;  (* the space around the data *)
  spot: Str;  (* numlist's mark *)

PROCEDURE NewName(s-: ARRAY OF CHAR): Name;
VAR n: Name;
BEGIN
  NEW(n); n.s := RoffStrings.New(s); RETURN n
END NewName;

(* coord.c *)

PROCEDURE CoordX*(pt: GrapSym.Point);
BEGIN
  xcoord := pt; xcflag := TRUE; margin := 0
END CoordX;

PROCEDURE CoordY*(pt: GrapSym.Point);
BEGIN
  ycoord := pt; ycflag := TRUE; margin := 0
END CoordY;

PROCEDURE CoordLog*(n: INTEGER);
BEGIN
  logcoord := n
END CoordLog;

PROCEDURE Min(a, b: LONGREAL): LONGREAL;
BEGIN
  IF a < b THEN RETURN a ELSE RETURN b END
END Min;

PROCEDURE Max(a, b: LONGREAL): LONGREAL;
BEGIN
  IF a > b THEN RETURN a ELSE RETURN b END
END Max;

(* coord: p's ranges set as given *)
PROCEDURE Coord*(p: GrapSym.Obj);
VAR b: GrapAttr.Buf; s: Str;
BEGIN
  INC(ncoord);
  IF (ncoord > 1) & RoffStrings.Equal(p.name^, dflt.s^) THEN
    GrapAttr.Clear(b); GrapAttr.Add(b, "gg"); GrapAttr.AddInt(b, ncoord);
    coordBuf.s := GrapAttr.Text(b, 9);
    dflt := coordBuf;
    p := GrapSym.Lookup(dflt.s^, TRUE)
  END;
  IF xcflag THEN
    p.coord := p.coord - p.coord MOD 2 + GrapSym.XFlag;
    p.pt.x := Min(xcoord.x, xcoord.y);
    p.pt1.x := Max(xcoord.x, xcoord.y);
    IF ODD(logcoord) & (p.pt.x <= 0) THEN
      s := GrapAttr.Fmt2("can't have log of x coord %g,%g", p.pt.x, p.pt1.x);
      GrapInput.Fatal(s^)
    END;
    xcflag := FALSE
  END;
  IF ycflag THEN
    IF ~ODD(p.coord DIV 2) THEN INC(p.coord, GrapSym.YFlag) END;
    p.pt.y := Min(ycoord.x, ycoord.y);
    p.pt1.y := Max(ycoord.x, ycoord.y);
    IF ODD(logcoord DIV 2) & (p.pt.y <= 0) THEN
      s := GrapAttr.Fmt2("can't have log of y coord %g,%g", p.pt.y, p.pt1.y);
      GrapInput.Fatal(s^)
    END;
    ycflag := FALSE
  END;
  p.log := logcoord;
  logcoord := 0;
  autoX := 0
END Coord;

(* resetcoord: p the current system, its name not shared *)
PROCEDURE ResetCoord*(p: GrapSym.Obj);
BEGIN
  NEW(curr); curr.s := p.name
END ResetCoord;

(* plot.c *)

(* xyname: pt in its system's xy_ macro *)
PROCEDURE XyName*(pt: GrapSym.Point): Str;
VAR p: GrapSym.Obj; b: GrapAttr.Buf; s: Str;
BEGIN
  p := pt.obj;
  IF ODD(p.log) THEN
    IF pt.x <= 0 THEN
      s := GrapAttr.Fmt1("can't take log of x coord %g", pt.x);
      GrapInput.Fatal(s^)
    END;
    pt.x := GrapMath.LogIt(pt.x)
  END;
  IF ODD(p.log DIV 2) THEN
    IF pt.y <= 0 THEN
      s := GrapAttr.Fmt1("can't take log of y coord %g", pt.y);
      GrapInput.Fatal(s^)
    END;
    pt.y := GrapMath.LogIt(pt.y)
  END;
  GrapAttr.Clear(b); GrapAttr.Add(b, "xy_"); GrapAttr.Add(b, p.name^);
  GrapAttr.AddChar(b, "("); GrapAttr.AddG(b, pt.x); GrapAttr.AddChar(b, ",");
  GrapAttr.AddG(b, pt.y); GrapAttr.AddChar(b, ")");
  RETURN GrapAttr.Text(b, 199)
END XyName;

(* line: type LINE or ARROW *)
PROCEDURE Line*(type: INTEGER; p1, p2: GrapSym.Point; desc: GrapSym.Attr);
VAR s, d: Str;
BEGIN
  IF type = GrapTables.LINE THEN GrapOut.String("line")
  ELSE GrapOut.String("arrow")
  END;
  d := GrapAttr.DescStr(desc); s := XyName(p1);
  GrapOut.Char(" "); GrapOut.String(d^);
  GrapOut.String(" from "); GrapOut.String(s^);
  GrapOut.String(" to "); s := XyName(p2); GrapOut.String(s^);
  GrapOut.Ln;
  GrapAttr.Range(p1); GrapAttr.Range(p2)
END Line;

PROCEDURE Circle*(r: LONGREAL; pt: GrapSym.Point);
VAR s: Str;
BEGIN
  s := XyName(pt);
  IF r > 0 THEN
    GrapOut.String("circle rad "); GrapOut.G(r); GrapOut.String(" at ")
  ELSE GrapOut.String('"\s-3\(ob\s0" at ')
  END;
  GrapOut.String(s^); GrapOut.Ln;
  GrapAttr.Range(pt)
END Circle;

(* pic: a line of pic written as it is, but its leading spaces *)
PROCEDURE Pic*(s: Str);
VAR i: LONGINT;
BEGIN
  i := 0;
  WHILE s[i] = " " DO INC(i) END;
  WHILE s[i] # 0X DO GrapOut.Char(s[i]); INC(i) END;
  GrapOut.Ln
END Pic;

(* plot: the strings at pt *)
PROCEDURE Plot*(sl: GrapSym.Attr; pt: GrapSym.Point);
VAR s, t: Str;
BEGIN
  s := GrapAttr.SlPrint(sl); t := XyName(pt);
  GrapOut.String(s^); GrapOut.String(" at "); GrapOut.String(t^); GrapOut.Ln;
  GrapAttr.Range(pt)
END Plot;

(* plotnum: f, in fmt or as "%g", at pt *)
PROCEDURE PlotNum*(f: LONGREAL; fmt: Str; pt: GrapSym.Point);
VAR s, t: Str;
BEGIN
  IF fmt # NIL THEN s := GrapAttr.Format1(fmt^, f, 99)
  ELSIF f >= 0 THEN s := GrapAttr.Fmt1("%g", f)
  ELSE s := GrapAttr.Fmt1("\-%g", -f)
  END;
  t := XyName(pt);
  GrapOut.Char('"'); GrapOut.String(s^); GrapOut.String('" at ');
  GrapOut.String(t^); GrapOut.Ln;
  GrapAttr.Range(pt)
END PlotNum;

(* drawdesc: p's path's description and mark; "new" begins it again *)
PROCEDURE DrawDesc*(type: INTEGER; p: GrapSym.Obj; desc: GrapSym.Attr; s: Str);
BEGIN
  p.attr := desc;
  p.attr.sval := s;
  IF type = GrapTables.NEWTOK THEN p.first := FALSE; autoX := 0 END
END DrawDesc;

(* next: pt the next point of p's path *)
PROCEDURE Next*(p: GrapSym.Obj; pt: GrapSym.Point; desc: GrapSym.Attr);
VAR s, d: Str;
BEGIN
  IF ~p.first THEN
    p.first := TRUE;
    s := XyName(pt);
    GrapOut.Char("L"); GrapOut.String(p.name^); GrapOut.String(": ");
    GrapOut.String(s^); GrapOut.Ln
  ELSE
    IF desc.type # 0 THEN d := GrapAttr.DescStr(desc)
    ELSE d := GrapAttr.DescStr(p.attr)
    END;
    s := XyName(pt);
    GrapOut.String("line "); GrapOut.String(d^);
    GrapOut.String(" from L"); GrapOut.String(p.name^); GrapOut.String(" to ");
    GrapOut.String(s^);
    GrapOut.String("; L"); GrapOut.String(p.name^); GrapOut.String(": Here");
    GrapOut.Ln
  END;
  IF (p.attr # NIL) & (p.attr.sval # NIL) THEN
    s := XyName(pt);
    GrapOut.Char('"'); GrapOut.String(p.attr.sval^); GrapOut.String('" at ');
    GrapOut.String(s^); GrapOut.Ln
  END;
  GrapAttr.Range(pt)
END Next;

(* numlist: the list of numbers plotted *)
PROCEDURE NumList*;
VAR p: GrapSym.Obj; pt: GrapSym.Point; i, n: INTEGER; ap: GrapSym.Attr;
BEGIN
  p := GrapSym.Lookup(curr.s^, TRUE); pt.obj := p;
  IF GrapAttr.nnum = 1 THEN
    GrapAttr.nnum := 2;
    GrapAttr.num[1] := GrapAttr.num[0];
    INC(autoX); GrapAttr.num[0] := autoX
  END;
  pt.x := GrapAttr.num[0];
  IF (p.attr # NIL) & (p.attr.sval # NIL) THEN spot := p.attr.sval END;
  n := GrapAttr.nnum;
  IF n > GrapAttr.MaxNum THEN n := GrapAttr.MaxNum END;  (* decision 11 *)
  FOR i := 1 TO n - 1 DO
    pt.y := GrapAttr.num[i];
    IF (p.attr = NIL) OR (p.attr.type = 0) THEN
      ap := GrapAttr.MakeSAttr(RoffStrings.New(spot^));
      Plot(ap, pt)
    ELSE Next(p, pt, p.attr)
    END
  END;
  GrapAttr.nnum := 0
END NumList;

(* reset's part: the graph's coordinate systems begun again, at the
   default *)
PROCEDURE Reset*;
BEGIN
  curr := dflt; ncoord := 0; autoX := 0; margin := Margin
END Reset;

BEGIN
  ggName := NewName("gg"); NEW(coordBuf); coordBuf.s := NIL;
  dflt := ggName; curr := ggName;
  ncoord := 0; xcflag := FALSE; ycflag := FALSE; logcoord := 0;
  autoX := 0; margin := Margin;
  spot := RoffStrings.New("\(bu")
END GrapPlot.
