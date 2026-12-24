MODULE GrapTicks;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* GrapTicks: grap's ticks, grids and frame: the ticks given by "ticks"
   and "grid", or made for the default coordinate system's range, and
   the frame's box and sides.

   Ported from heirloom-doctools' grap/ticks.c (all of it but
   desc_str, which is GrapAttr's) and grap/frame.c (all of it), at
   2e9b0c6, under their licence, the Lucent Public License 1.02
   (LICENSE.d/LUCENT.LICENSE). Their header:

	Changes by Gunnar Ritter, Freiburg i. Br., Germany, October 2005.

	Derived from Plan 9 v4 /sys/src/cmd/grap/

	Copyright (C) 2003, Lucent Technologies Inc. and others.
	All Rights Reserved.

	Distributed under the terms of the Lucent Public License Version 1.02.

	Sccsid @(#)ticks.c	1.4 (gritter) 11/27/05
	Sccsid @(#)frame.c	1.3 (gritter) 10/18/05

   What the C does, which this keeps:
   - The ticks of a statement are gathered (at most 200), then written
     for each side named, their labels formatted with the format given
     (in a buffer of 100) or "%g".
   - Automatic ticks go on the default coordinate system's range: at
     a step of 1, 2 or 5 times a power of 10, or at the powers of 10
     (and 2 and 5 times them, if the range is under 100) on a log
     scale that spans lograt (5) or more.
   - A frame's side given a description is written with it, at most
     99 bytes.

   The loops' values are rounded to doubles as they go, as on every
   host but i386's x87 they are. *)

IMPORT RoffStrings, RoffReals, GrapSym, GrapInput, GrapOut, GrapTables,
  GrapMath, GrapAttr, GrapPlot, GrapMain;

CONST
  MaxTick = 200;  (* MAXTICK *)
  Slop = 1.001D0;  (* SLOP *)
  AllSides = GrapSym.Left + GrapSym.Right + GrapSym.Top + GrapSym.Bot;

TYPE
  Str = RoffStrings.String;

VAR
  ntick: INTEGER;
  tickval: ARRAY MaxTick OF LONGREAL;  (* one axis's ticks *)
  tickstr: ARRAY MaxTick OF Str;  (* and their labels' formats *)
  tside*: INTEGER;  (* the sides of these ticks or grid lines *)
  tlist: BOOLEAN;  (* their values given *)
  toffside: INTEGER;  (* no ticks on these sides *)
  goffside: INTEGER;  (* no ticks on a grid's lines on these *)
  tickDir*: INTEGER;  (* tick_dir: INTOK or OUT *)
  autoticks*: INTEGER;  (* the sides of the automatic ticks *)
  autodir*: INTEGER;  (* the sides whose automatic ticks go in *)
  xtmin, xtmax, ytmin, ytmax: LONGREAL;  (* the ticks' ranges *)
  xquant, yquant: LONGREAL;  (* their steps *)
  xmult, ymult: LONGREAL;  (* never set: written as 0 *)
  lograt: LONGREAL;
  gridDesc: GrapSym.Attr;

  frameHt*, frameWid*: LONGREAL;  (* frame_ht, frame_wid *)
  nsides: INTEGER;
  sides: ARRAY 4 OF ARRAY 40 OF CHAR;
  newsides: ARRAY 4 OF Str;

PROCEDURE ["C", "floor"] CFloor(x: LONGREAL): LONGREAL;
PROCEDURE ["C", "ceil"] CCeil(x: LONGREAL): LONGREAL;

PROCEDURE Has(set, side: INTEGER): BOOLEAN;
BEGIN
  RETURN ODD(set DIV side)
END Has;

(* set less the sides of off *)
PROCEDURE Less(set, off: INTEGER): INTEGER;
VAR s: INTEGER;
BEGIN
  s := 1;
  WHILE s <= GrapSym.Left DO
    IF Has(set, s) & Has(off, s) THEN DEC(set, s) END;
    s := s * 2
  END;
  RETURN set
END Less;

PROCEDURE Or(a, b: INTEGER): INTEGER;
BEGIN
  RETURN a + Less(b, a)
END Or;

PROCEDURE And(a, b: INTEGER): INTEGER;
BEGIN
  RETURN Less(a, Less(a, b))
END And;

PROCEDURE SaveTick*(f: LONGREAL; s: Str);
VAR m: Str;
BEGIN
  IF ntick >= MaxTick THEN
    m := GrapAttr.Fmt1("too many ticks (%g)", MaxTick); GrapInput.Fatal(m^)
  END;
  tickval[ntick] := f; tickstr[ntick] := s; INC(ntick)
END SaveTick;

PROCEDURE DfltTick(f: LONGREAL);
BEGIN
  IF f = 0 THEN f := 0 END;  (* no negative zero *)
  IF f >= 0 THEN SaveTick(f, RoffStrings.New("%g"))
  ELSE SaveTick(f, RoffStrings.New("\%g"))
  END
END DfltTick;

PROCEDURE TickSide*(n: INTEGER);
BEGIN
  tside := Or(tside, n)
END TickSide;

PROCEDURE TickOff*(side: INTEGER);
BEGIN
  toffside := Or(toffside, side)
END TickOff;

(* the grid's ticks off on the sides given before (ugh, says the C) *)
PROCEDURE GridTickOff*;
BEGIN
  goffside := tside
END GridTickOff;

PROCEDURE SetList*;
BEGIN
  tlist := TRUE
END SetList;

PROCEDURE TickDir*(dir: INTEGER; val: LONGREAL; explicit: BOOLEAN);
BEGIN
  tickDir := dir;
  IF explicit THEN GrapMain.ticklen := val END
END TickDir;

(* ticks: the automatic ticks set after a "ticks" or "grid" *)
PROCEDURE Ticks*;
CONST BT = GrapSym.Bot + GrapSym.Top; LR = GrapSym.Left + GrapSym.Right;
BEGIN
  IF toffside # 0 THEN autoticks := Less(autoticks, toffside) END;
  IF tlist THEN
    IF And(tside, BT) # 0 THEN autoticks := Less(autoticks, BT) END;
    IF And(tside, LR) # 0 THEN autoticks := Less(autoticks, LR) END
  END;
  IF (tside # 0) & ~tlist THEN
    IF tickDir = GrapTables.INTOK THEN autodir := Or(autodir, tside) END;
    IF And(tside, BT) # 0 THEN
      autoticks := Less(autoticks, BT) + And(tside, BT)
    END;
    IF And(tside, LR) # 0 THEN
      autoticks := Less(autoticks, LR) + And(tside, LR)
    END
  END;
  tlist := FALSE; tside := 0; toffside := 0; goffside := 0;
  tickDir := GrapTables.OUT
END Ticks;

PROCEDURE ModFloor(f, t: LONGREAL): LONGREAL;
BEGIN
  t := ABS(t);
  RETURN RoffReals.Double(CFloor(f / t) * t)
END ModFloor;

PROCEDURE ModCeil(f, t: LONGREAL): LONGREAL;
BEGIN
  t := ABS(t);
  RETURN RoffReals.Double(CCeil(f / t) * t)
END ModCeil;

(* sidelog: whether side is on a log scale *)
PROCEDURE SideLog(log, side: INTEGER): BOOLEAN;
BEGIN
  RETURN ODD(log) & ((And(side, GrapSym.Bot + GrapSym.Top) # 0) OR (side = 0))
    OR ODD(log DIV 2) & (And(side, GrapSym.Left + GrapSym.Right) # 0)
END SideLog;

PROCEDURE MakeTick(type: INTEGER; name: Str; side, inflag: INTEGER;
  val: LONGREAL; lab: Str; lenstr, descstr: ARRAY OF CHAR);
VAR wid: LONGREAL; s: ARRAY 40 OF CHAR; in: BOOLEAN;

  PROCEDURE Dir(yes, no: ARRAY OF CHAR);
  BEGIN
    IF in THEN GrapOut.String(yes) ELSE GrapOut.String(no) END;
    GrapOut.Char(" "); GrapOut.String(lenstr)
  END Dir;

BEGIN
  GrapOut.Char(09X); GrapOut.String("line "); GrapOut.String(descstr);
  GrapOut.Char(" ");
  in := And(inflag, side) # 0;
  IF side = GrapSym.Bot THEN
    Dir("up", "down"); GrapOut.String(" from (x_"); GrapOut.String(name^);
    GrapOut.Char("("); GrapOut.G(val); GrapOut.String("),0)")
  ELSIF side = GrapSym.Top THEN
    Dir("down", "up"); GrapOut.String(" from (x_"); GrapOut.String(name^);
    GrapOut.Char("("); GrapOut.G(val); GrapOut.String("),frameht)")
  ELSIF side = GrapSym.Left THEN
    Dir("right", "left"); GrapOut.String(" from (0,y_");
    GrapOut.String(name^); GrapOut.Char("("); GrapOut.G(val);
    GrapOut.String("))")
  ELSIF side = GrapSym.Right THEN
    Dir("left", "right"); GrapOut.String(" from (framewid,y_");
    GrapOut.String(name^); GrapOut.Char("("); GrapOut.G(val);
    GrapOut.String("))")
  END;
  GrapOut.Ln;
  IF (type = GrapTables.GRID) & (And(side, goffside) # 0) THEN RETURN END;
  IF lab # NIL THEN
    wid := RoffStrings.Length(lab^) / 7.5D0;
    IF tickDir # GrapTables.INTOK THEN wid := wid + 0.1D0 END;
    IF side = GrapSym.Bot THEN
      GrapOut.Char(09X); GrapOut.String('box invis "'); GrapOut.String(lab^);
      GrapOut.String('" ht .25 wid 0 with .n at last line.')
    ELSIF side = GrapSym.Top THEN
      GrapOut.Char(09X); GrapOut.String('box invis "'); GrapOut.String(lab^);
      GrapOut.String('" ht .2 wid 0 with .s at last line.')
    ELSIF side = GrapSym.Left THEN
      GrapOut.Char(09X); GrapOut.Char('"'); GrapOut.String(lab^);
      GrapOut.String(' " wid ');
      RoffReals.Format(wid, "f", 2, FALSE, s); GrapOut.String(s);
      GrapOut.String(" rjust at last line.")
    ELSE
      GrapOut.Char(09X); GrapOut.String('" '); GrapOut.String(lab^);
      GrapOut.String('" wid ');
      RoffReals.Format(wid, "f", 2, FALSE, s); GrapOut.String(s);
      GrapOut.String(" ljust at last line.")
    END;
    IF tickDir = GrapTables.INTOK THEN GrapOut.String("start")
    ELSE GrapOut.String("end")
    END;
    GrapAttr.LabAdjust;
    GrapOut.Ln
  END
END MakeTick;

PROCEDURE PrintTicks(type: INTEGER; explicit: BOOLEAN; p: GrapSym.Obj;
  lenstr, descstr: ARRAY OF CHAR);
VAR i, inside, side: INTEGER; logflag: BOOLEAN; tv: LONGREAL; m: Str;
  b: GrapAttr.Buf;
BEGIN
  i := 0;
  WHILE (i < ntick) & (tickstr[i] = NIL) DO INC(i) END;
  IF (i >= ntick) & (type = GrapTables.TICKS) THEN
    FOR i := 0 TO ntick - 1 DO
      GrapAttr.Clear(b);
      IF tickval[i] >= 0 THEN GrapAttr.AddG(b, tickval[i])
      ELSE GrapAttr.Add(b, "\-"); GrapAttr.AddG(b, -tickval[i])
      END;
      tickstr[i] := GrapAttr.Text(b, 99)
    END
  ELSE
    FOR i := 0 TO ntick - 1 DO
      IF tickstr[i] # NIL THEN
        tickstr[i] := GrapAttr.Format1(tickstr[i]^, tickval[i], 99)
      END
    END
  END;
  logflag := SideLog(p.log, tside);
  FOR i := 0 TO ntick - 1 DO
    tv := tickval[i];
    GrapAttr.HalfRange(p, tside, tv);
    IF logflag THEN
      IF tv <= 0 THEN
        m := GrapAttr.Fmt1("can't take log of tick value %g", tv);
        GrapInput.Fatal(m^)
      END;
      tv := GrapMath.LogIt(tv)
    END;
    IF type = GrapTables.GRID THEN inside := AllSides
    ELSIF explicit THEN
      IF tickDir = GrapTables.INTOK THEN inside := tside ELSE inside := 0 END
    ELSE inside := autodir
    END;
    side := GrapSym.Bot;
    WHILE side # 0 DO
      IF Has(tside, side) THEN
        MakeTick(type, p.name, side, inside, tv, tickstr[i], lenstr, descstr)
      END;
      IF side = GrapSym.Bot THEN side := GrapSym.Top
      ELSIF side = GrapSym.Top THEN side := GrapSym.Left
      ELSIF side = GrapSym.Left THEN side := GrapSym.Right
      ELSE side := 0
      END
    END;
    tickstr[i] := NIL
  END;
  ntick := 0
END PrintTicks;

(* ticklist: the ticks gathered written, explicit if their values were
   given *)
PROCEDURE TickList*(p: GrapSym.Obj; explicit: BOOLEAN);
BEGIN
  IF p = NIL THEN RETURN END;
  GrapOut.String("Ticks_"); GrapOut.String(p.name^); GrapOut.String(":");
  GrapOut.Ln; GrapOut.Char(09X); GrapOut.String("ticklen = ");
  GrapOut.G(GrapMain.ticklen); GrapOut.Ln;
  PrintTicks(GrapTables.TICKS, explicit, p, "ticklen", "")
END TickList;

PROCEDURE LogTick(v, lb, ub: LONGREAL);
BEGIN
  (* the C's slop is 1.0, "was 1.001" *)
  IF (lb <= v) & (ub >= v) THEN DfltTick(v) END
END LogTick;

PROCEDURE AutoAxis(p: GrapSym.Obj; flag: INTEGER; xl, xu, q, tmin, tmax: LONGREAL);
VAR x: LONGREAL;
BEGIN
  IF xl >= xu THEN DfltTick(xl)
  ELSIF ODD(p.log DIV flag) & (xu / xl >= lograt) THEN
    x := q;
    WHILE x < xu DO
      LogTick(x, xl, xu);
      IF xu / xl <= 100 THEN
        LogTick(RoffReals.Double(2 * x), xl, xu);
        LogTick(RoffReals.Double(5 * x), xl, xu)
      END;
      x := RoffReals.Double(x * 10)
    END
  ELSE
    xl := ModCeil(tmin - q / 100, q);
    xu := RoffReals.Double(ModFloor(tmax + q / 100, q) + q / 2);
    x := xl;
    WHILE x <= xu DO DfltTick(x); x := RoffReals.Double(x + q) END
  END
END AutoAxis;

(* do_autoticks: the automatic ticks of the default coordinate system,
   p *)
PROCEDURE DoAutoTicks*(p: GrapSym.Obj);
CONST BT = GrapSym.Bot + GrapSym.Top; LR = GrapSym.Left + GrapSym.Right;

  PROCEDURE Pair(a, b: LONGREAL);
  BEGIN
    GrapOut.G(a); GrapOut.Char(","); GrapOut.G(b)
  END Pair;

BEGIN
  IF p = NIL THEN RETURN END;
  GrapOut.String("Autoticks:"); GrapOut.Char(09X); GrapOut.String("# x ");
  GrapOut.G(p.pt.x); GrapOut.String(".."); GrapOut.G(p.pt1.x);
  GrapOut.String(", y "); GrapOut.G(p.pt.y); GrapOut.String("..");
  GrapOut.G(p.pt1.y);
  GrapOut.String(";   xt "); Pair(xtmin, xtmax);
  GrapOut.String(", yt "); Pair(ytmin, ytmax);
  GrapOut.String(", xq,xm = "); Pair(xquant, xmult);
  GrapOut.String(", yq,ym = "); Pair(yquant, ymult); GrapOut.Ln;
  IF (And(autoticks, BT) # 0) & (p.pt1.x >= p.pt.x) THEN
    AutoAxis(p, GrapSym.XFlag, p.pt.x, p.pt1.x, xquant, xtmin, xtmax);
    tside := And(autoticks, BT);
    TickList(p, FALSE)
  END;
  IF (And(autoticks, LR) # 0) & (p.pt1.y >= p.pt.y) THEN
    AutoAxis(p, GrapSym.YFlag, p.pt.y, p.pt1.y, yquant, ytmin, ytmax);
    tside := And(autoticks, LR);
    TickList(p, FALSE)
  END
END DoAutoTicks;

PROCEDURE AutoSide(p: GrapSym.Obj; x: BOOLEAN);
VAR r, s, d, ub, lb: LONGREAL;
BEGIN
  IF x THEN lb := p.pt.x; ub := p.pt1.x; xtmin := lb; xtmax := ub
  ELSE lb := p.pt.y; ub := p.pt1.y; ytmin := lb; ytmax := ub
  END;
  IF ub <= lb THEN RETURN END;  (* the C's cop-out on little ranges *)
  d := RoffReals.Double(ub - lb);
  r := 1; s := 1;
  WHILE d * s < 10 DO s := RoffReals.Double(s * 10) END;
  d := RoffReals.Double(d * s);
  WHILE 10 * r < d DO r := RoffReals.Double(r * 10) END;
  IF r > d / 3 THEN r := RoffReals.Double(r / 2)
  ELSIF r <= d / 6 THEN r := RoffReals.Double(r * 2)
  END;
  IF x THEN xquant := RoffReals.Double(r / s)
  ELSE yquant := RoffReals.Double(r / s)
  END
END AutoSide;

PROCEDURE AutoLog(p: GrapSym.Obj; x: BOOLEAN);
VAR r, s, t, ub, lb: LONGREAL; flg: BOOLEAN;
BEGIN
  IF x THEN
    lb := p.pt.x; ub := p.pt1.x; xtmin := lb; xtmax := ub;
    flg := ODD(p.coord)
  ELSE
    lb := p.pt.y; ub := p.pt1.y; ytmin := lb; ytmax := ub;
    flg := ODD(p.coord DIV 2)
  END;
  s := 1;
  WHILE lb * s < 1 DO s := RoffReals.Double(s * 10) END;
  lb := RoffReals.Double(lb * s); ub := RoffReals.Double(ub * s);
  r := 1;
  WHILE 10 * r < lb DO r := RoffReals.Double(r * 10) END;
  t := 1;
  WHILE t < ub DO t := RoffReals.Double(t * 10) END;
  IF x THEN xquant := RoffReals.Double(r / s)
  ELSE yquant := RoffReals.Double(r / s)
  END;
  IF flg THEN RETURN END;
  IF ub / lb < 100 THEN
    IF lb >= 5 * r THEN r := RoffReals.Double(r * 5)
    ELSIF lb >= 2 * r THEN r := RoffReals.Double(r * 2)
    END;
    IF ub * 5 <= t THEN t := RoffReals.Double(t / 5)
    ELSIF ub * 2 <= t THEN t := RoffReals.Double(t / 2)
    END;
    IF x THEN xtmin := RoffReals.Double(r / s); xtmax := RoffReals.Double(t / s)
    ELSE ytmin := RoffReals.Double(r / s); ytmax := RoffReals.Double(t / s)
    END
  END
END AutoLog;

(* setauto: the automatic ticks' ranges and steps, for the default
   coordinate system, which is returned (NIL if it has none) *)
PROCEDURE SetAuto*(): GrapSym.Obj;
VAR p, q: GrapSym.Obj;
BEGIN
  q := GrapSym.Lookup("lograt", FALSE);
  IF q # NIL THEN lograt := q.fval END;
  p := GrapSym.objlist;
  WHILE (p # NIL)
    & ~((p.type = GrapTables.NAME) & (p.name^ = GrapPlot.dflt.s^)) DO
    p := p.next
  END;
  IF p # NIL THEN
    IF ODD(p.log) & (p.pt1.x / p.pt.x >= lograt) THEN AutoLog(p, TRUE)
    ELSE AutoSide(p, TRUE)
    END;
    IF ODD(p.log DIV 2) & (p.pt1.y / p.pt.y >= lograt) THEN AutoLog(p, FALSE)
    ELSE AutoSide(p, FALSE)
    END
  END;
  RETURN p
END SetAuto;

(* iterator: the ticks from from to to, by by under op, fmt their
   labels' format, or NIL for the default *)
PROCEDURE Iterator*(from, to: LONGREAL; op: CHAR; by: LONGREAL; fmt: Str);
VAR x, lim: LONGREAL; b: GrapAttr.Buf; s: Str; n: LONGINT;

  PROCEDURE Save(x: LONGREAL);
  BEGIN
    IF fmt # NIL THEN SaveTick(x, RoffStrings.New(fmt^)) ELSE DfltTick(x) END
  END Save;

  (* x is still within the limit, the C's test *)
  PROCEDURE Within(x: LONGREAL): BOOLEAN;
  BEGIN
    RETURN ((op = "+") OR (op = " ") OR (op = "*")) & (x <= lim)
      OR ((op = "-") OR (op = "/")) & (x >= to)
  END Within;

  PROCEDURE Step(x: LONGREAL): LONGREAL;
  BEGIN
    IF (op = "+") OR (op = " ") THEN x := RoffReals.Double(x + by)
    ELSIF op = "-" THEN x := RoffReals.Double(x - by)
    ELSIF op = "*" THEN x := RoffReals.Double(x * by)
    ELSE x := RoffReals.Double(x / by)
    END;
    RETURN x
  END Step;

BEGIN
  IF GrapSym.dbg THEN
    GrapAttr.Clear(b); GrapAttr.Add(b, "iterate from "); GrapAttr.AddG(b, from);
    GrapAttr.Add(b, " to "); GrapAttr.AddG(b, to);
    GrapAttr.Add(b, " by "); GrapAttr.AddG(b, by);
    GrapAttr.Add(b, ", op = "); GrapAttr.AddChar(b, op);
    GrapAttr.Add(b, ", fmt=");
    IF fmt # NIL THEN GrapAttr.Add(b, fmt^) END;
    GrapAttr.AddChar(b, 0AX);
    s := GrapAttr.Text(b, MAX(LONGINT)); GrapAttr.Trace(s^)
  END;
  IF (op = "+") OR (op = " ") THEN
    lim := RoffReals.Double(to + RoffReals.Double((Slop - 1) * by))
  ELSIF op = "*" THEN lim := RoffReals.Double(Slop * to)
  ELSE lim := to
  END;
  IF (op = "+") OR (op = " ") OR (op = "-") OR (op = "*") OR (op = "/") THEN
    (* An iterator that never reaches its limit warns and draws nothing
       (the user's #4b of Phase 12.1, chunk 2, 2026-12-14): one that
       starts past it, which the C passed over in silence (from 10 to
       -10 by *2), and one whose first step doesn't bring it nearer
       and that would go past the C's 200 ticks, where the C stopped
       with "too many ticks" (from 1 to 10 by *1, by -1 away from the
       limit). An iterator that nears its limit but would make more
       than 200 ticks still stops the C's way. *)
    n := 0; x := from;
    WHILE (n <= MaxTick) & Within(x) DO INC(n); x := Step(x) END;
    IF (n = 0) OR (n > MaxTick)
        & (ABS(Step(from) - to) >= ABS(from - to)) THEN
      GrapAttr.Clear(b); GrapAttr.Add(b, "ticks from "); GrapAttr.AddG(b, from);
      GrapAttr.Add(b, " to "); GrapAttr.AddG(b, to);
      GrapAttr.Add(b, " never reach their limit");
      s := GrapAttr.Text(b, MAX(LONGINT)); GrapInput.Warning(s^)
    ELSE
      x := from;
      WHILE Within(x) DO Save(x); x := Step(x) END
    END
  END
END Iterator;

PROCEDURE GridDesc*(a: GrapSym.Attr);
BEGIN
  gridDesc := a
END GridDesc;

(* gridlist: the grid's lines written *)
PROCEDURE GridList*(p: GrapSym.Obj);
VAR d: Str;
BEGIN
  GrapOut.String("Grid_"); GrapOut.String(p.name^); GrapOut.Char(":");
  GrapOut.Ln;
  tickDir := GrapTables.INTOK;
  d := GrapAttr.DescStr(gridDesc);
  IF (And(tside, GrapSym.Bot + GrapSym.Top) # 0) OR (tside = 0) THEN
    PrintTicks(GrapTables.GRID, FALSE, p, "frameht", d^)
  ELSE
    PrintTicks(GrapTables.GRID, FALSE, p, "framewid", d^)
  END;
  gridDesc := NIL
END GridList;

(* endstat's part: the ticks' state for the next statement *)
PROCEDURE EndStat*;
BEGIN
  ntick := 0; tside := 0; tickDir := GrapTables.OUT
END EndStat;

(* setup's part: the ticks' state for a new graph *)
PROCEDURE Reset*;
BEGIN
  autoticks := GrapSym.Left + GrapSym.Bot; autodir := 0;
  tside := 0; tlist := FALSE; toffside := 0; tickDir := GrapTables.OUT
END Reset;

(* frame.c *)

(* frame: the frame's box and sides written, and forgotten *)
PROCEDURE Frame*;
VAR i: INTEGER;
BEGIN
  GrapOut.Char(09X); GrapOut.String("frameht = "); GrapOut.G(frameHt);
  GrapOut.Ln;
  GrapOut.Char(09X); GrapOut.String("framewid = "); GrapOut.G(frameWid);
  GrapOut.Ln;
  GrapOut.String("Frame:"); GrapOut.Char(09X);
  GrapOut.String("box ht frameht wid framewid with .sw at 0,0 ");
  IF nsides = 0 THEN GrapOut.Ln
  ELSE
    GrapOut.String("invis"); GrapOut.Ln;
    FOR i := 0 TO 3 DO
      IF newsides[i] # NIL THEN
        GrapOut.String(newsides[i]^); newsides[i] := NIL
      ELSE GrapOut.String(sides[i])
      END;
      GrapOut.Ln
    END;
    nsides := 0
  END
END Frame;

PROCEDURE FrameHt*(f: LONGREAL);
BEGIN
  frameHt := f
END FrameHt;

PROCEDURE FrameWid*(f: LONGREAL);
BEGIN
  frameWid := f
END FrameWid;

(* frameside: a side of the frame, all four if type is 0, given desc *)
PROCEDURE FrameSide*(type: INTEGER; desc: GrapSym.Attr);
VAR n: INTEGER; b: GrapAttr.Buf; d: Str;
BEGIN
  INC(nsides);
  IF type = 0 THEN
    FrameSide(GrapSym.Top, desc); FrameSide(GrapSym.Bot, desc);
    FrameSide(GrapSym.Left, desc); FrameSide(GrapSym.Right, desc)
  ELSE
    IF type = GrapSym.Top THEN n := 0
    ELSIF type = GrapSym.Bot THEN n := 1
    ELSIF type = GrapSym.Left THEN n := 2
    ELSE n := 3
    END;
    d := GrapAttr.DescStr(desc);
    GrapAttr.Clear(b); GrapAttr.Add(b, sides[n]); GrapAttr.AddChar(b, " ");
    GrapAttr.Add(b, d^);
    newsides[n] := GrapAttr.Text(b, 99)
  END
END FrameSide;

BEGIN
  ntick := 0; tside := 0; tlist := FALSE; toffside := 0; goffside := 0;
  tickDir := GrapTables.OUT; autoticks := GrapSym.Left + GrapSym.Bot;
  autodir := 0; lograt := 5; gridDesc := NIL;
  xtmin := 0; xtmax := 0; ytmin := 0; ytmax := 0;
  xquant := 0; yquant := 0; xmult := 0; ymult := 0;
  frameHt := 0; frameWid := 0; nsides := 0;
  sides[0] := "	line from Frame.nw to Frame.ne";
  sides[1] := "	line from Frame.sw to Frame.se";
  sides[2] := "	line from Frame.sw to Frame.nw";
  sides[3] := "	line from Frame.se to Frame.ne"
END GrapTicks.
