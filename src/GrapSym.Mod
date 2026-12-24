MODULE GrapSym;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* GrapSym: grap's values, names, points and attributes.

   Ported from heirloom-doctools' grap/grap.h (YYSTYPE, Obj, Point,
   Attr, the flags), grap/misc.c's lookup, getvar and setvar,
   grap/main.c's objlist, ptmin and ptmax, and grap/print.c's reset's
   list of names, at 2e9b0c6, under their licence, the Lucent Public
   License 1.02 (LICENSE.d/LUCENT.LICENSE). Their header:

	Changes by Gunnar Ritter, Freiburg i. Br., Germany, October 2005.

	Derived from Plan 9 v4 /sys/src/cmd/grap/

	Copyright (C) 2003, Lucent Technologies Inc. and others.
	All Rights Reserved.

	Distributed under the terms of the Lucent Public License Version 1.02.

	Sccsid @(#)misc.c	1.3 (gritter) 10/18/05

   What the C does, which this keeps:
   - Every name is one list (objlist), a new name put first: the
     definitions, the variables, the coordinate systems and the
     names that are only named. A name is made a NAME, its range
     (pt, pt1) the widest it can be the wrong way round, so the first
     point sets it.
   - A name given a value becomes a VARNAME; "pointsize" given one
     sets the size of the graph's text too (setvar's kludge).
   - At each graph, the names other than definitions and variables
     are forgotten (reset), the order of those kept reversed.
   - A value is the C's union: each use sets and reads only the field
     its kind needs, so the fields here are apart, not shared.
   - -d (dbg) traces each look-up on standard output. *)

IMPORT RoffStrings, RoffOut, GrapTables;

CONST
  Big = 1.0D30;

  (* grap.h's flags *)
  XFlag* = 1; YFlag* = 2;  (* coord, log *)
  InTick* = 1; OutTick* = 2;
  Bot* = 1; Top* = 2; Right* = 4; Left* = 8;  (* sides *)
  RJust* = 1; LJust* = 2; Above* = 4; Below* = 8;  (* text *)

TYPE
  Str* = RoffStrings.String;
  Obj* = POINTER TO ObjDesc;
  Attr* = POINTER TO AttrDesc;

  Point* = RECORD
    obj*: Obj;
    x*, y*: LONGREAL
  END;

  (* DASH 1.1, or "..." rjust size *.5 *)
  AttrDesc* = RECORD
    type*: INTEGER;
    fval*: LONGREAL;
    sval*: Str;
    just*: INTEGER;  (* a string's justification *)
    op*: INTEGER;  (* a string's size's operator *)
    next*: Attr
  END;

  (* a name and what it is: type is NAME, VARNAME or DEFNAME
     (GrapTables) *)
  ObjDesc* = RECORD
    name*: Str;
    val*: Str;  (* a definition's body *)
    fval*: LONGREAL;  (* a variable's value *)
    pt*, pt1*: Point;  (* a coordinate system's minimum and maximum *)
    type*: INTEGER;
    first*: BOOLEAN;  (* an item seen *)
    coord*: INTEGER;  (* XFlag, YFlag: its range given by coord *)
    log*: INTEGER;  (* XFlag, YFlag *)
    attr*: Attr;
    next*: Obj
  END;

  (* YYSTYPE *)
  Value* = RECORD
    i*: INTEGER;
    p*: Str;
    f*: LONGREAL;
    pt*: Point;
    op*: Obj;
    ap*: Attr
  END;

VAR
  objlist*: Obj;
  ptmin*, ptmax*: Point;
  dbg*: BOOLEAN;  (* -d *)
  pointsize*: INTEGER;  (* the text's size, if psSet *)
  psSet*: BOOLEAN;

(* lookup: s's name, made if inst and it isn't there; NIL if not *)
PROCEDURE Lookup*(s-: ARRAY OF CHAR; inst: BOOLEAN): Obj;
VAR p: Obj; found: BOOLEAN;
BEGIN
  p := objlist; found := FALSE;
  WHILE (p # NIL) & ~found DO
    IF RoffStrings.Equal(s, p.name^) THEN found := TRUE ELSE p := p.next END
  END;
  IF (p = NIL) & inst THEN
    NEW(p);
    p.name := RoffStrings.New(s);
    p.type := GrapTables.NAME;
    p.pt := ptmax; p.pt1 := ptmin;
    p.fval := 0;
    p.next := objlist;
    objlist := p
  END;
  IF dbg THEN
    RoffOut.String("lookup("); RoffOut.String(s); RoffOut.Char(",");
    IF inst THEN RoffOut.Char("1") ELSE RoffOut.Char("0") END;
    RoffOut.String(") = ");
    IF found THEN RoffOut.Char("1") ELSE RoffOut.Char("0") END;
    RoffOut.Ln
  END;
  RETURN p
END Lookup;

(* getvar *)
PROCEDURE GetVar*(p: Obj): LONGREAL;
BEGIN
  RETURN p.fval
END GetVar;

(* (int) x: truncated, x86's lowest int if it is out of range, as
   PicMath's Int *)
PROCEDURE Int*(x: LONGREAL): INTEGER;
BEGIN
  IF (x > -2147483649.0D0) & (x < 2147483648.0D0) THEN
    IF x < 0 THEN RETURN -SHORT(ENTIER(-x)) ELSE RETURN SHORT(ENTIER(x)) END
  END;
  RETURN MIN(INTEGER)
END Int;

(* setvar: p a variable of value f; "pointsize" the text's size too,
   the C's int of it *)
PROCEDURE SetVar*(p: Obj; f: LONGREAL): LONGREAL;
BEGIN
  IF RoffStrings.Equal(p.name^, "pointsize") THEN
    pointsize := Int(f); psSet := TRUE
  END;
  p.type := GrapTables.VARNAME;
  p.fval := f;
  RETURN f
END SetVar;

(* reset's list: only the definitions and the variables kept, in the
   order reversed, as the C keeps them *)
PROCEDURE Reset*;
VAR p, np, deflist: Obj;
BEGIN
  deflist := NIL; p := objlist;
  WHILE p # NIL DO
    np := p.next;
    IF (p.type = GrapTables.DEFNAME) OR (p.type = GrapTables.VARNAME) THEN
      p.next := deflist; deflist := p
    END;
    p := np
  END;
  objlist := deflist
END Reset;

BEGIN
  objlist := NIL; dbg := FALSE; pointsize := 10; psSet := FALSE;
  ptmin.obj := NIL; ptmin.x := -Big; ptmin.y := -Big;
  ptmax.obj := NIL; ptmax.x := Big; ptmax.y := Big
END GrapSym.
