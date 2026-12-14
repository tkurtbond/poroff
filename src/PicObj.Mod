MODULE PicObj;
(* PicObj: a picture's objects, attributes and texts, and the places
   and sizes found from them, misc.c; the state main.c keeps for a
   picture (the current point and direction, the extremes) and its
   default variables (setdefaults, resetvar, checkscale); and
   sprintf's formats.

   Ported from heirloom-doctools' pic/misc.c and pic/main.c at
   2e9b0c6, under their licence, the Lucent Public License 1.02
   (LICENSE.d/LUCENT.LICENSE). Their header:

	Changes by Gunnar Ritter, Freiburg i. Br., Germany, October 2005.

	Derived from Plan 9 v4 /sys/src/cmd/pic/

	Copyright (C) 2003, Lucent Technologies Inc. and others.
	All Rights Reserved.

	Distributed under the terms of the Lucent Public License Version 1.02.

	Sccsid @(#)misc.c	1.3 (gritter) 10/18/05
	Sccsid @(#)main.c	1.6 (gritter) 12/5/05

   What the C does, which this keeps:
   - An object's position and values are C floats (REAL here), so they
     are rounded to single precision as they are stored, and read back
     so.
   - "-d"'s trace (dprintf) is written to standard output, among the
     picture's own lines.
   - A value (YYSTYPE) is a union in the C: each field here is apart,
     so a value read by a field its maker didn't set reads 0 or NIL.

   What it fixes (decision 11):
   - A place that isn't one (a name of no place, an object a block
     doesn't have, the value of a statement that has none, such as
     "A: copy ...") was a null or wild pointer the C read through;
     here it is a place at 0,0 (Safe).
   - Every object has room for two values, so whatpos's reading of a
     troff line's first two (which it has none of) reads 0.
   - A [...]'s .start and .end were the start of the object whose
     number is the block's centre's x, truncated (cx is in o_val[2],
     which whatpos takes for an object's number), and past the
     objects' ends the C read what lay there; here they are the
     block's centre, as gpic gives them (the user's #2c).
   - sprintf's arguments past those given were the values an earlier
     sprintf left (the first five) or what the registers held; here
     they are 0. More than 100 of them wrote past exprlist; here the
     rest are dropped.
   - text[ntext-1] with no text yet (an isolated "ljust" before any
     string) wrote before the array; here it does nothing. *)

IMPORT SYSTEM, RoffOut, RoffReals, RoffStrings, PicSym, PicInput,
  T := PicTables;

CONST
  (* hvmode, the direction objects are joined in: pic.h's R_DIR etc.,
     so that ODD(hvmode) is vertical *)
  RDir* = 0; UDir* = 1; LDir* = 2; DDir* = 3;

  MaxExpr = 100;  (* exprlist's size *)
  SprintfMax = 999;  (* sprintgen's buf, less its NUL *)

TYPE
  Object* = PicSym.Object;
  Str* = RoffStrings.String;
  Value* = PicSym.Value;

  (* Attr: an attribute of the object being made *)
  Attr* = RECORD
    type*, sub*: INTEGER;
    val*: Value;
    kind: CHAR  (* the field the maker set, for -d's trace: "i", "f",
      "o", "p" *)
  END;

  (* Text: a string of an object, with its placing (CENTER etc.) *)
  Text* = RECORD
    type*: INTEGER;
    val*: Str
  END;

  Objects = POINTER TO ARRAY OF Object;
  Attrs = POINTER TO ARRAY OF Attr;
  Texts = POINTER TO ARRAY OF Text;

  Default = RECORD
    name: ARRAY 12 OF CHAR;
    val: LONGREAL;
    scalable: BOOLEAN  (* changed when "scale" is *)
  END;

VAR
  objlist*: Objects;
  nobj*: INTEGER;
  attr*: Attrs;
  nattr*: INTEGER;
  text*: Texts;
  ntext*: INTEGER;
  ntext1*: INTEGER;  (* the first text of the next object *)
  curx*, cury*: LONGREAL;  (* where the next object goes *)
  hvmode*: INTEGER;
  xmin*, ymin*, xmax*, ymax*: LONGREAL;  (* the picture's extremes *)
  nowhere: Object;  (* the place 0,0, for a place that isn't one *)
  defaults: ARRAY 20 OF Default;
  exprlist: ARRAY MaxExpr OF LONGREAL;
  nexpr: INTEGER;

(* -d's trace: whether it is on, and its pieces *)
PROCEDURE Debug*(): BOOLEAN;
BEGIN
  RETURN PicInput.dbg # 0
END Debug;

PROCEDURE OutG*(x: LONGREAL);
VAR s: ARRAY 400 OF CHAR;
BEGIN
  RoffReals.G(x, s); RoffOut.String(s)
END OutG;

(* x as "%.<prec>f" *)
PROCEDURE OutF*(x: LONGREAL; prec: INTEGER);
VAR s: ARRAY 2 * RoffReals.MaxPrec + 400 OF CHAR;
BEGIN
  RoffReals.Format(x, "f", prec, FALSE, s); RoffOut.String(s)
END OutF;

(* s as "%s" writes it, "(null)" for none *)
PROCEDURE OutS*(s: Str);
BEGIN
  IF s = NIL THEN RoffOut.String("(null)") ELSE RoffOut.String(s^) END
END OutS;

(* n as "%o" writes it *)
PROCEDURE OutOctal*(n: HUGEINT);
VAR d: ARRAY 24 OF CHAR; k: INTEGER;
BEGIN
  k := 0;
  REPEAT d[k] := CHR(ORD("0") + SHORT(n MOD 8)); n := n DIV 8; INC(k) UNTIL n = 0;
  WHILE k > 0 DO DEC(k); RoffOut.Char(d[k]) END
END OutOctal;

(* n in decimal, appended to s at i *)
PROCEDURE AppendInt*(VAR s: ARRAY OF CHAR; VAR i: INTEGER; n: LONGINT);
VAR d: ARRAY 24 OF CHAR; k: INTEGER; neg: BOOLEAN; m: HUGEINT;
BEGIN
  (* in HUGEINT, so as the lowest LONGINT can be negated; Oberon's DIV
     floors, so a negative number is made positive first *)
  neg := n < 0; m := n; IF neg THEN m := -m END; k := 0;
  REPEAT d[k] := CHR(ORD("0") + SHORT(SHORT(m MOD 10))); m := m DIV 10; INC(k)
  UNTIL m = 0;
  IF neg THEN
    s[i] := "-"; INC(i)
  END;
  WHILE k > 0 DO DEC(k); s[i] := d[k]; INC(i) END;
  s[i] := 0X
END AppendInt;

(* t appended to s at i *)
PROCEDURE Append*(VAR s: ARRAY OF CHAR; VAR i: INTEGER; t-: ARRAY OF CHAR);
VAR j: INTEGER;
BEGIN
  j := 0;
  WHILE (t[j] # 0X) & (i < LEN(s) - 1) DO s[i] := t[j]; INC(i); INC(j) END;
  s[i] := 0X
END Append;

(* p, or the place 0,0 if p is none *)
PROCEDURE Safe*(p: Object): Object;
BEGIN
  IF p = NIL THEN
    IF nowhere = NIL THEN
      NEW(nowhere); nowhere.type := T.PLACE; NEW(nowhere.val, 2);
      nowhere.val[0] := 0; nowhere.val[1] := 0
    END;
    nowhere.x := 0; nowhere.y := 0;  (* in case a block moved it *)
    RETURN nowhere
  END;
  RETURN p
END Safe;

(* setdir: hvmode from LEFT, RIGHT, UP or DOWN *)
PROCEDURE SetDir*(n: INTEGER);
BEGIN
  CASE n OF
  | T.UP: hvmode := UDir
  | T.DOWN: hvmode := DDir
  | T.LEFT: hvmode := LDir
  | T.RIGHT: hvmode := RDir
  ELSE
  END
END SetDir;

(* curdir: hvmode as RIGHT, LEFT, UP or DOWN *)
PROCEDURE CurDir*(): INTEGER;
BEGIN
  CASE hvmode OF
  | RDir: RETURN T.RIGHT
  | LDir: RETURN T.LEFT
  | UDir: RETURN T.UP
  | DDir: RETURN T.DOWN
  END
END CurDir;

(* getcomp: p's x, y, height, width or radius (t is DOTX etc.); a
   size an object doesn't have is looked for as the next one, as the
   C's cases fall through, to the warning *)
PROCEDURE GetComp*(p: Object; t: INTEGER): LONGREAL;
BEGIN
  p := Safe(p);
  IF t = T.DOTX THEN RETURN p.x
  ELSIF t = T.DOTY THEN RETURN p.y
  END;
  IF t = T.DOTWID THEN
    CASE p.type OF
    | T.BOX, T.BLOCK, T.TEXT: RETURN p.val[0]
    | T.CIRCLE, T.ELLIPSE: RETURN 2 * LONG(p.val[0])
    | T.LINE, T.ARROW: RETURN LONG(p.val[0]) - p.x
    | T.PLACE: RETURN 0
    ELSE t := T.DOTHT
    END
  END;
  IF t = T.DOTHT THEN
    CASE p.type OF
    | T.BOX, T.BLOCK, T.TEXT: RETURN p.val[1]
    | T.CIRCLE, T.ELLIPSE: RETURN 2 * LONG(p.val[1])
    | T.LINE, T.ARROW: RETURN LONG(p.val[1]) - p.y
    | T.PLACE: RETURN 0
    ELSE t := T.DOTRAD
    END
  END;
  IF (t = T.DOTRAD) & ((p.type = T.CIRCLE) OR (p.type = T.ELLIPSE)) THEN
    RETURN p.val[0]
  END;
  PicInput.Warning("you asked for a weird dimension or position");
  RETURN 0
END GetComp;

(* exprsave: an argument of sprintf *)
PROCEDURE ExprSave*(f: LONGREAL);
BEGIN
  IF nexpr < MaxExpr THEN exprlist[nexpr] := f; INC(nexpr) END
END ExprSave;

(* sprintgen: fmt with the arguments saved, as snprintf writes it
   into 1000 bytes. Its conversions of doubles ("%e", "%f", "%g" and
   their capitals), with their flags, width and precision, take the
   arguments in turn, 0 past those given; "%%" is "%". Any other
   conversion, which the C passed a double where it wanted another
   type, is copied as it is written, and the first is warned of, as
   gpic does (the user's #6b of 2026-12-13); a "%" at the end is
   copied too, unwarned, as gpic does. *)
PROCEDURE SprintGen*(fmt: Str): Str;
VAR buf: ARRAY SprintfMax + 1 OF CHAR; n, i, j, width, prec, arg, pad: INTEGER;
  minus, plus, space, alt, zero, warned: BOOLEAN; conv: CHAR; x: LONGREAL;
  msg: ARRAY 64 OF CHAR;
  body: ARRAY 2 * RoffReals.MaxPrec + 400 OF CHAR; sign: ARRAY 2 OF CHAR;

  PROCEDURE Put(c: CHAR);
  BEGIN
    IF n < SprintfMax THEN buf[n] := c; INC(n) END
  END Put;

  (* digits at fmt[j], as a number, j left after them *)
  PROCEDURE Number(): INTEGER;
  VAR v: INTEGER;
  BEGIN
    v := 0;
    WHILE (fmt[j] >= "0") & (fmt[j] <= "9") DO
      IF v < 100000 THEN v := v * 10 + ORD(fmt[j]) - ORD("0") END;
      INC(j)
    END;
    RETURN v
  END Number;

BEGIN
  n := 0; i := 0; arg := 0; warned := FALSE;
  WHILE fmt[i] # 0X DO
    IF fmt[i] # "%" THEN Put(fmt[i]); INC(i)
    ELSE
      j := i + 1;
      minus := FALSE; plus := FALSE; space := FALSE; alt := FALSE; zero := FALSE;
      LOOP
        CASE fmt[j] OF
        | "-": minus := TRUE
        | "+": plus := TRUE
        | " ": space := TRUE
        | "#": alt := TRUE
        | "0": zero := TRUE
        | "'":
        ELSE EXIT
        END;
        INC(j)
      END;
      width := Number();
      prec := -1;
      IF fmt[j] = "." THEN INC(j); prec := Number() END;
      WHILE (fmt[j] = "l") OR (fmt[j] = "L") DO INC(j) END;
      conv := fmt[j];
      IF conv = "%" THEN Put("%"); i := j + 1
      ELSIF (CAP(conv) = "E") OR (CAP(conv) = "F") OR (CAP(conv) = "G") THEN
        IF arg < nexpr THEN x := exprlist[arg] ELSE x := 0 END;
        INC(arg);
        RoffReals.Format(x, CHR(ORD(CAP(conv)) - ORD("A") + ORD("a")), prec, alt, body);
        IF (conv >= "A") & (conv <= "Z") THEN
          FOR j := 0 TO SHORT(RoffStrings.Length(body)) - 1 DO body[j] := CAP(body[j]) END
        END;
        sign := "";
        IF body[0] = "-" THEN
          sign := "-"; j := 1
        ELSE
          j := 0;
          IF plus THEN sign := "+" ELSIF space THEN sign := " " END
        END;
        pad := width - SHORT(RoffStrings.Length(sign) + RoffStrings.Length(body) - j);
        (* "0" pads after the sign, but not an infinity or a NaN *)
        IF zero & ~minus & (body[j] >= "0") & (body[j] <= "9") THEN
          IF sign[0] # 0X THEN Put(sign[0]) END;
          WHILE pad > 0 DO Put("0"); DEC(pad) END
        ELSE
          IF ~minus THEN WHILE pad > 0 DO Put(" "); DEC(pad) END END;
          IF sign[0] # 0X THEN Put(sign[0]) END
        END;
        WHILE body[j] # 0X DO Put(body[j]); INC(j) END;
        WHILE pad > 0 DO Put(" "); DEC(pad) END;
        i := i + 1;
        (* past the conversion *)
        WHILE fmt[i] # conv DO INC(i) END;
        INC(i)
      ELSE
        (* copied as written, to its conversion *)
        IF (conv # 0X) & ~warned THEN
          msg := "invalid sprintf conversion specifier '?'";
          msg[RoffStrings.Length(msg) - 2] := conv;
          PicInput.Warning(msg); warned := TRUE
        END;
        IF conv # 0X THEN INC(j) END;
        WHILE i < j DO Put(fmt[i]); INC(i) END
      END
    END
  END;
  buf[n] := 0X;
  nexpr := 0;
  RETURN RoffStrings.New(buf)
END SprintGen;

(* makeattr: an attribute added; type 0 and value 0 clears them for
   the next statement *)
PROCEDURE MakeAttr*(type, sub: INTEGER; val: Value; kind: CHAR);
VAR a: Attrs; k: INTEGER; bits: HUGEINT;
BEGIN
  IF (type = 0) & (val.i = 0) & (kind = "i") THEN nattr := 0; RETURN END;
  IF nattr >= LEN(attr^) THEN
    NEW(a, LEN(attr^) + 100);
    FOR k := 0 TO nattr - 1 DO a[k] := attr[k] END;
    attr := a
  END;
  IF Debug() THEN
    (* the value's first 32 bits as an int, its low ones on the C's
       little-endian hosts; a pointer's are given as 0 *)
    RoffOut.String("attr "); RoffOut.Int(nattr); RoffOut.String(":  ");
    RoffOut.Int(type); RoffOut.Char(" "); RoffOut.Int(sub); RoffOut.Char(" ");
    IF kind = "i" THEN RoffOut.Int(val.i)
    ELSIF kind = "f" THEN
      bits := SYSTEM.VAL(HUGEINT, val.f) MOD 100000000H;
      IF bits >= 80000000H THEN bits := bits - 100000000H END;
      RoffOut.Int(bits)
    ELSE RoffOut.Int(0)
    END;
    RoffOut.Ln
  END;
  attr[nattr].type := type; attr[nattr].sub := sub; attr[nattr].val := val;
  attr[nattr].kind := kind;
  INC(nattr)
END MakeAttr;

PROCEDURE MakeFAttr*(type, sub: INTEGER; f: LONGREAL);
VAR v: Value;
BEGIN
  v.f := f; MakeAttr(type, sub, v, "f")
END MakeFAttr;

PROCEDURE MakeOAttr*(type: INTEGER; o: Object);
VAR v: Value;
BEGIN
  v.o := o; MakeAttr(type, 0, v, "o")
END MakeOAttr;

PROCEDURE MakeIAttr*(type, i: INTEGER);
VAR v: Value;
BEGIN
  v.i := i; MakeAttr(type, 0, v, "i")
END MakeIAttr;

(* maketattr: a text attribute: a string and its placing, or, with no
   string, a placing alone *)
PROCEDURE MakeTAttr*(sub: INTEGER; p: Str);
VAR v: Value;
BEGIN
  v.p := p; MakeAttr(T.TEXTATTR, sub, v, "p")
END MakeTAttr;

(* addtattr: a placing added to the last text attribute *)
PROCEDURE AddTAttr*(sub: INTEGER);
BEGIN
  IF nattr > 0 THEN
    attr[nattr - 1].sub := SYSTEM.VAL(INTEGER,
      SYSTEM.VAL(SET, attr[nattr - 1].sub) + SYSTEM.VAL(SET, sub))
  END
END AddTAttr;

(* makevattr: a variable's name, for reset *)
PROCEDURE MakeVAttr*(p: Str);
VAR v: Value;
BEGIN
  v.p := p; MakeAttr(T.VARNAME, 0, v, "p")
END MakeVAttr;

(* makenode: a new object of type with room for n values (two at
   least), at the current point *)
PROCEDURE MakeNode*(type, n: INTEGER): Object;
VAR p: Object; o: Objects; k: INTEGER;
BEGIN
  NEW(p);
  p.type := type; p.count := n; p.nobj := nobj; p.mode := hvmode;
  p.x := SHORT(curx); p.y := SHORT(cury);
  p.nt1 := ntext1; p.nt2 := ntext; ntext1 := ntext;
  IF n < 2 THEN NEW(p.val, 2) ELSE NEW(p.val, n) END;
  FOR k := 0 TO SHORT(LEN(p.val^)) - 1 DO p.val[k] := 0 END;
  IF nobj >= LEN(objlist^) THEN
    NEW(o, 2 * LEN(objlist^));
    FOR k := 0 TO nobj - 1 DO o[k] := objlist[k] END;
    objlist := o
  END;
  objlist[nobj] := p; INC(nobj);
  RETURN p
END MakeNode;

(* extreme: the extremes widened to x, y *)
PROCEDURE Extreme*(x, y: LONGREAL);
BEGIN
  IF x > xmax THEN xmax := x END;
  IF y > ymax THEN ymax := y END;
  IF x < xmin THEN xmin := x END;
  IF y < ymin THEN ymin := y END
END Extreme;

(* makepos: a place at x, y *)
PROCEDURE MakePos*(x, y: LONGREAL): Object;
VAR p: Object;
BEGIN
  p := MakeNode(T.PLACE, 0);
  p.x := SHORT(x); p.y := SHORT(y);
  RETURN p
END MakePos;

(* makebetween: the place f of the way from p1 to p2 *)
PROCEDURE MakeBetween*(f: LONGREAL; p1, p2: Object): Object;
VAR p: Object;
BEGIN
  IF Debug() THEN RoffOut.String("fraction = "); OutF(f, 2); RoffOut.Ln END;
  p1 := Safe(p1); p2 := Safe(p2);
  p := MakeNode(T.PLACE, 0);
  p.x := SHORT(p1.x + f * (LONG(p2.x) - p1.x));
  p.y := SHORT(p1.y + f * (LONG(p2.y) - p1.y));
  RETURN p
END MakeBetween;

PROCEDURE ["C", "sqrt"] Sqrt(x: LONGREAL): LONGREAL;

(* a circle's or an ellipse's corner, its radii x1, y1, from its
   centre x, y *)
PROCEDURE Around(corner: INTEGER; VAR x, y: LONGREAL; x1, y1: LONGREAL);
BEGIN
  CASE corner OF
  | T.NORTH: y := y + y1
  | T.SOUTH: y := y - y1
  | T.EAST: x := x + x1
  | T.WEST: x := x - x1
  | T.NE: x := x + 0.707D0 * x1; y := y + 0.707D0 * y1
  | T.SE: x := x + 0.707D0 * x1; y := y - 0.707D0 * y1
  | T.NW: x := x - 0.707D0 * x1; y := y + 0.707D0 * y1
  | T.SW: x := x - 0.707D0 * x1; y := y - 0.707D0 * y1
  ELSE
  END
END Around;

(* whatpos: where p's corner is, in px, py. A block's start and end
   are its centre, as gpic gives them (the user's #2c of 2026-12-13):
   the C looked them up as the first and last objects in the block,
   which a block given up, or holding none, left no object, and it
   crashed *)
PROCEDURE WhatPos*(p: Object; corner: INTEGER; VAR px, py: LONGREAL);
VAR x, y, x1, y1: LONGREAL;
BEGIN
  p := Safe(p);
  IF Debug() THEN
    (* the C wrote p's address, in octal; its number here *)
    RoffOut.String("whatpos "); OutOctal(p.nobj); RoffOut.Char(" ");
    RoffOut.Int(p.type); RoffOut.Char(" "); RoffOut.Int(corner); RoffOut.Ln
  END;
  x := p.x; y := p.y; x1 := 0; y1 := 0;
  IF (p.type # T.PLACE) & (p.type # T.MOVE) THEN x1 := p.val[0]; y1 := p.val[1] END;
  CASE p.type OF
  | T.BOX, T.BLOCK, T.TEXT:
    CASE corner OF
    | T.NORTH: y := y + y1 / 2
    | T.SOUTH: y := y - y1 / 2
    | T.EAST: x := x + x1 / 2
    | T.WEST: x := x - x1 / 2
    | T.NE: x := x + x1 / 2; y := y + y1 / 2
    | T.SW: x := x - x1 / 2; y := y - y1 / 2
    | T.SE: x := x + x1 / 2; y := y - y1 / 2
    | T.NW: x := x - x1 / 2; y := y + y1 / 2
    ELSE  (* the centre: START, ENDTOK, a block's too (#2c) *)
    END
  | T.ARC:
    IF corner = T.START THEN
      IF ODD(p.attr DIV PicSym.CwArc) THEN x := p.val[2]; y := p.val[3]
      ELSE x := x1; y := y1
      END
    ELSIF corner = T.ENDTOK THEN
      IF ODD(p.attr DIV PicSym.CwArc) THEN x := x1; y := y1
      ELSE x := p.val[2]; y := p.val[3]
      END
    ELSE
      x1 := Sqrt((x1 - x) * (x1 - x) + (y1 - y) * (y1 - y)); y1 := x1;
      Around(corner, x, y, x1, y1)
    END
  | T.CIRCLE, T.ELLIPSE: Around(corner, x, y, x1, y1)
  | T.LINE, T.SPLINE, T.ARROW:
    CASE corner OF
    | T.START:
    | T.ENDTOK: x := x1; y := y1
    | T.NORTH: IF y1 > y THEN x := x1; y := y1 END
    | T.SOUTH: IF y1 < y THEN x := x1; y := y1 END
    | T.EAST: IF x1 > x THEN x := x1; y := y1 END
    | T.WEST: IF x1 < x THEN x := x1; y := y1 END
    ELSE x := (x + x1) / 2; y := (y + y1) / 2
    END
  ELSE
  END;
  IF Debug() THEN
    RoffOut.String("whatpos returns "); OutG(x); RoffOut.Char(" "); OutG(y); RoffOut.Ln
  END;
  px := x; py := y
END WhatPos;

(* getpos: a place at p's corner *)
PROCEDURE GetPos*(p: Object; corner: INTEGER): Object;
VAR x, y: LONGREAL;
BEGIN
  WhatPos(p, corner, x, y);
  RETURN MakePos(x, y)
END GetPos;

(* gethere: a place at the current point *)
PROCEDURE GetHere*(): Object;
BEGIN
  IF Debug() THEN
    RoffOut.String("gethere "); OutG(curx); RoffOut.Char(" "); OutG(cury); RoffOut.Ln
  END;
  RETURN MakePos(curx, cury)
END GetHere;

(* "there is no <n>th <what>", and exit *)
PROCEDURE NoNth(n: INTEGER; what-: ARRAY OF CHAR);
VAR s: ARRAY 64 OF CHAR; i: INTEGER;
BEGIN
  i := 0; Append(s, i, "there is no "); AppendInt(s, i, n); Append(s, i, "th ");
  Append(s, i, what);
  PicInput.Fatal(s)
END NoNth;

(* getlast: the n'th last object of type t, outside blocks *)
PROCEDURE GetLast*(n, t: INTEGER): Object;
VAR i, k: INTEGER; p: Object;
BEGIN
  k := n; i := nobj - 1;
  WHILE i >= 0 DO
    p := objlist[i];
    IF p.type = T.BLOCKEND THEN
      i := SHORT(ENTIER(p.val[4]))  (* the block's first object *)
    ELSIF p.type = t THEN
      DEC(k);
      IF k <= 0 THEN
        IF Debug() THEN
          RoffOut.String("got a last of x,y= "); OutG(p.x); RoffOut.Char(",");
          OutG(p.y); RoffOut.Ln
        END;
        RETURN p
      END
    END;
    DEC(i)
  END;
  NoNth(n, "last");
  RETURN NIL
END GetLast;

(* getfirst: the n'th object of type t, outside blocks unless t is a
   block *)
PROCEDURE GetFirst*(n, t: INTEGER): Object;
VAR i, k: INTEGER; p: Object;
BEGIN
  k := n; i := 0;
  WHILE i < nobj DO
    p := objlist[i];
    IF (p.type = T.BLOCK) & (t # T.BLOCK) THEN
      i := SHORT(ENTIER(p.val[5])) + 1  (* the block's end *)
    ELSIF p.type = t THEN
      DEC(k);
      IF k <= 0 THEN
        IF Debug() THEN
          RoffOut.String("got a first of x,y= "); OutG(p.x); RoffOut.Char(",");
          OutG(p.y); RoffOut.Ln
        END;
        RETURN p
      END
    END;
    INC(i)
  END;
  NoNth(n, "");
  RETURN NIL
END GetFirst;

(* getblk: s's value in block p, or nothing, with an error *)
PROCEDURE GetBlk(p: Object; s: Str; VAR v: Value);
VAR stp: PicSym.Symbol; m: ARRAY 4200 OF CHAR; i: INTEGER; o: Object;
BEGIN
  v.i := 0; v.p := NIL; v.o := NIL; v.f := 0; v.st := NIL;
  p := Safe(p); i := 0;
  IF p.type # T.BLOCK THEN
    Append(m, i, "."); Append(m, i, s^); Append(m, i, " is not in that block");
    PicInput.Error(m);
    RETURN
  END;
  stp := p.symtab;
  WHILE stp # NIL DO
    IF RoffStrings.Equal(s^, stp.name^) THEN
      IF Debug() THEN
        o := Safe(stp.val.o);
        RoffOut.String("getblk "); RoffOut.String(s^); RoffOut.String(" found x,y= ");
        OutG(o.x); RoffOut.Char(","); OutG(o.y); RoffOut.Ln
      END;
      v := stp.val;
      RETURN
    END;
    stp := stp.next
  END;
  Append(m, i, "there is no ."); Append(m, i, s^); Append(m, i, " in that []");
  PicInput.Error(m)
END GetBlk;

(* getblkvar: variable s of block p *)
PROCEDURE GetBlkVar*(p: Object; s: Str): LONGREAL;
VAR v: Value;
BEGIN
  GetBlk(p, s, v); RETURN v.f
END GetBlkVar;

(* getblock: place s of block p *)
PROCEDURE GetBlock*(p: Object; s: Str): Object;
VAR v: Value;
BEGIN
  GetBlk(p, s, v); RETURN v.o
END GetBlock;

(* fixpos: p moved by x, y *)
PROCEDURE FixPos*(p: Object; x, y: LONGREAL): Object;
BEGIN
  p := Safe(p);
  IF Debug() THEN
    RoffOut.String("fixpos returns "); OutG(p.x + x); RoffOut.Char(" ");
    OutG(p.y + y); RoffOut.Ln
  END;
  RETURN MakePos(p.x + x, p.y + y)
END FixPos;

(* addpos: p moved by q *)
PROCEDURE AddPos*(p, q: Object): Object;
BEGIN
  p := Safe(p); q := Safe(q);
  IF Debug() THEN
    RoffOut.String("addpos returns "); OutG(LONG(p.x) + q.x); RoffOut.Char(" ");
    OutG(LONG(p.y) + q.y); RoffOut.Ln
  END;
  RETURN MakePos(LONG(p.x) + q.x, LONG(p.y) + q.y)
END AddPos;

(* subpos: p moved back by q *)
PROCEDURE SubPos*(p, q: Object): Object;
BEGIN
  p := Safe(p); q := Safe(q);
  IF Debug() THEN
    RoffOut.String("subpos returns "); OutG(LONG(p.x) - q.x); RoffOut.Char(" ");
    OutG(LONG(p.y) - q.y); RoffOut.Ln
  END;
  RETURN MakePos(LONG(p.x) - q.x, LONG(p.y) - q.y)
END SubPos;

(* savetext: a text of the object being made *)
PROCEDURE SaveText*(t: INTEGER; s: Str);
VAR a: Texts; k: INTEGER;
BEGIN
  IF ntext >= LEN(text^) THEN
    NEW(a, LEN(text^) + 200);
    FOR k := 0 TO ntext - 1 DO a[k] := text[k] END;
    text := a
  END;
  text[ntext].type := t; text[ntext].val := s;
  IF Debug() THEN
    RoffOut.String("saving "); RoffOut.Int(t); RoffOut.String(" text "); OutS(s);
    RoffOut.String(" at "); RoffOut.Int(ntext); RoffOut.Ln
  END;
  INC(ntext)
END SaveText;

(* the default variables' values (setdefaults) *)
PROCEDURE SetDefaults*;
VAR i: INTEGER; v: Value; s: PicSym.Symbol;
BEGIN
  FOR i := 0 TO LEN(defaults) - 1 DO
    v.f := defaults[i].val;
    s := PicSym.MakeVar(RoffStrings.New(defaults[i].name), T.VARNAME, v)
  END
END SetDefaults;

(* resetvar: the variables listed in the attributes, or all of them,
   given their defaults again *)
PROCEDURE ResetVar*;
VAR i, j: INTEGER;
BEGIN
  IF nattr = 0 THEN SetDefaults; RETURN END;
  FOR i := 0 TO nattr - 1 DO
    j := 0;
    WHILE j < LEN(defaults) DO
      IF (attr[i].val.p # NIL) & RoffStrings.Equal(defaults[j].name, attr[i].val.p^) THEN
        PicSym.SetFval(defaults[j].name, defaults[j].val);
        j := LEN(defaults)
      END;
      INC(j)
    END
  END
END ResetVar;

(* checkscale: if s is "scale", the scalable variables scaled *)
PROCEDURE CheckScale*(s: Str);
VAR i: INTEGER; scale: LONGREAL;
BEGIN
  IF RoffStrings.Equal(s^, "scale") THEN
    scale := PicInput.GetFval("scale");
    FOR i := 1 TO LEN(defaults) - 1 DO
      IF defaults[i].scalable THEN
        PicSym.SetFval(defaults[i].name, defaults[i].val * scale)
      END
    END
  END
END CheckScale;

(* reset's part: the last picture's objects, attributes and texts
   gone, and its point, direction and extremes *)
PROCEDURE Reset*;
BEGIN
  nobj := 0; nattr := 0; ntext := 0; ntext1 := 0;
  curx := 0; cury := 0; hvmode := RDir;
  xmin := 30000; ymin := 30000; xmax := -30000; ymax := -30000
END Reset;

PROCEDURE Def(i: INTEGER; name: ARRAY OF CHAR; val: LONGREAL; scalable: BOOLEAN);
BEGIN
  COPY(name, defaults[i].name); defaults[i].val := val;
  defaults[i].scalable := scalable
END Def;

BEGIN
  NEW(objlist, 1000); NEW(attr, 100); NEW(text, 1000);
  nowhere := NIL; nexpr := 0;
  Reset;
  Def(0, "scale", 1, TRUE);
  Def(1, "lineht", 0.5D0, TRUE);
  Def(2, "linewid", 0.5D0, TRUE);
  Def(3, "moveht", 0.5D0, TRUE);
  Def(4, "movewid", 0.5D0, TRUE);
  Def(5, "dashwid", 0.5D0 / 10, TRUE);
  Def(6, "boxht", 0.5D0, TRUE);
  Def(7, "boxwid", 0.75D0, TRUE);
  Def(8, "circlerad", 0.5D0 / 2, TRUE);
  Def(9, "arcrad", 0.5D0 / 2, TRUE);
  Def(10, "ellipseht", 0.5D0, TRUE);
  Def(11, "ellipsewid", 0.75D0, TRUE);
  Def(12, "arrowht", 0.5D0 / 5, TRUE);
  Def(13, "arrowwid", 0.5D0 / 10, TRUE);
  Def(14, "arrowhead", 2, FALSE);
  Def(15, "textht", 0, TRUE);
  Def(16, "textwid", 0, TRUE);
  Def(17, "maxpsht", 11, FALSE);
  Def(18, "maxpswid", 8.5D0, FALSE);
  Def(19, "fillval", 0.7D0, FALSE)
END PicObj.
