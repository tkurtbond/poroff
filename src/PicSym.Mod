MODULE PicSym;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* PicSym: pic's values, objects and symbol tables.

   Ported from heirloom-doctools' pic/pic.h (YYSTYPE, obj, struct
   symtab, struct pushstack) and pic/symtab.c (makevar, lookup,
   freesymtab, freedef, setfval), at 2e9b0c6, under their licence, the
   Lucent Public License 1.02 (LICENSE.d/LUCENT.LICENSE). Their header:

	Changes by Gunnar Ritter, Freiburg i. Br., Germany, October 2005.

	Derived from Plan 9 v4 /sys/src/cmd/pic/

	Copyright (C) 2003, Lucent Technologies Inc. and others.
	All Rights Reserved.

	Distributed under the terms of the Lucent Public License Version 1.02.

	Sccsid @(#)symtab.c	1.3 (gritter) 10/18/05

   getvar and getfval, which warn, are in PicInput, with the messages.

   What the C does, which this keeps:
   - The tables are a stack, one for the picture and one more for each
     block ([...]) open: a name is made in the top one (makevar, which
     puts a new name first), found in any, the top first (lookup), and
     a definition is removed only from the top one (freedef).
   - A value is the C's union: each use sets and reads only the field
     its kind needs, so the fields here are apart, not shared. *)

IMPORT RoffStrings, PicTables;

CONST
  NBrack* = 20;  (* NBRACK, blockgen.c: blocks open at once *)

  (* pic.h's attributes: arrowheads and line styles *)
  Default* = 0;
  Head1* = 1; Head2* = 2; Head12* = Head1 + Head2;
  Invis* = 4;
  CwArc* = 8;  (* a clockwise arc *)
  DotBit* = 16; DashBit* = 32;
  FillBit* = 64;  (* gray fill on boxes and the like *)
  NoEdgeBit* = 128;  (* no edge on a filled object *)

  (* pic.h's text attributes; Center is a corner too *)
  Center* = 1; LJust* = 2; RJust* = 4; Above* = 8; Below* = 16;
  Spread* = 32;

TYPE
  String* = RoffStrings.String;
  Symbol* = POINTER TO SymbolDesc;
  Object* = POINTER TO ObjectDesc;

  (* YYSTYPE *)
  Value* = RECORD
    i*: INTEGER;
    p*: String;
    o*: Object;
    f*: LONGREAL;
    st*: Symbol
  END;

  (* struct symtab: type is VARNAME, PLACENAME, DEFNAME or BLOCKEND
     (PicTables) *)
  SymbolDesc* = RECORD
    name*: String;
    type*: INTEGER;
    val*: Value;
    next*: Symbol
  END;

  (* obj: o_val holds floats, as the C's ofloat is *)
  ObjectDesc* = RECORD
    type*, count*, nobj*, mode*: INTEGER;
    x*, y*: REAL;
    nt1*, nt2*: INTEGER;
    attr*, size*, nhead*: INTEGER;
    symtab*: Symbol;
    ddval*, fillval*: REAL;
    val*: POINTER TO ARRAY OF REAL
  END;

  (* struct pushstack: a block's saved state, and its names *)
  Frame* = RECORD
    x*, y*: LONGREAL;
    hvmode*: INTEGER;
    xmin*, ymin*, xmax*, ymax*: LONGREAL;
    symtab*: Symbol
  END;

VAR
  stack*: ARRAY NBrack + 1 OF Frame;  (* the C's NBRACK, with room for the deepest block's table, which the C kept past its end (decision 11) *)
  nstack*: INTEGER;  (* the top table's index *)

(* makevar: s's symbol in the top table, made (first) if it isn't
   there, given type t and value v *)
PROCEDURE MakeVar*(s: String; t: INTEGER; v: Value): Symbol;
VAR p: Symbol;
BEGIN
  p := stack[nstack].symtab;
  WHILE (p # NIL) & ~RoffStrings.Equal(s^, p.name^) DO p := p.next END;
  IF p = NIL THEN
    NEW(p); p.next := stack[nstack].symtab; stack[nstack].symtab := p
  END;
  p.name := s; p.type := t; p.val := v;
  RETURN p
END MakeVar;

(* lookup: s's symbol in the tables, the top one first, or NIL *)
PROCEDURE Lookup*(s-: ARRAY OF CHAR): Symbol;
VAR i: INTEGER; p: Symbol;
BEGIN
  FOR i := nstack TO 0 BY -1 DO
    p := stack[i].symtab;
    WHILE p # NIL DO
      IF RoffStrings.Equal(s, p.name^) THEN RETURN p END;
      p := p.next
    END
  END;
  RETURN NIL
END Lookup;

(* freedef: s's definition removed from the top table, if s is there
   and a definition; nothing said if not, as the C's warning is
   commented out *)
PROCEDURE FreeDef*(s-: ARRAY OF CHAR);
VAR p, q: Symbol;
BEGIN
  p := stack[nstack].symtab; q := NIL;
  WHILE (p # NIL) & ~RoffStrings.Equal(s, p.name^) DO q := p; p := p.next END;
  IF (p # NIL) & (p.type = PicTables.DEFNAME) THEN
    IF q = NIL THEN stack[nstack].symtab := p.next ELSE q.next := p.next END
  END
END FreeDef;

(* setfval: s's value set to f, if s is a name *)
PROCEDURE SetFval*(s-: ARRAY OF CHAR; f: LONGREAL);
VAR p: Symbol;
BEGIN
  p := Lookup(s);
  IF p # NIL THEN p.val.f := f END
END SetFval;

BEGIN
  nstack := 0
END PicSym.
