MODULE TroffNames;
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
 * Copyright 2004 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "n3.c	1.11	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)n3.c	1.181 (gritter) 10/23/09
 *)
(*
 * Changes Copyright (c) 2014 Steffen Nurpmeso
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
(* TroffNames: troff's names of requests, macros, strings and
   registers. From heirloom-doctools' troff/n3.c, _pjw, mapget, mapadd,
   makerq, macname and laststr; CDDL, as they are.

   A name of one or two characters is the number TroffChars.Pair (PAIR)
   makes of them, the first in the low byte. A longer name (with -x 2
   or more) is MaxRq2 plus its place in a table of the long names,
   found through 128 buckets by its _pjw hash; a name, once there, is
   never taken out, so its number lasts. Names read from input are 7-bit (getach
   and mgetach end a name at a byte of 200X or more), and so are the
   names troff makes itself.

   Reading a name from the input (getrq, getls, maybemore) is the input
   layer's, Phase 7.3: it calls Find, Add and SetLast here. *)

IMPORT SYSTEM, RoffStrings, TroffChars;

CONST
  MaxRq2* = 65536;  (* the first number of a long name *)
  NC = 1024;  (* the longest name kept, as in laststr *)

TYPE
  String* = RoffStrings.String;
  Entry = POINTER TO EntryDesc;
  EntryDesc = RECORD
    link: Entry;
    n: INTEGER  (* the name's place in had *)
  END;
  Names = POINTER TO ARRAY OF String;

VAR
  lastrq*: INTEGER;  (* the request being carried out, for messages *)
  map: ARRAY 128 OF Entry;
  had: Names;  (* the long names, by place *)
  hadn: INTEGER;  (* how many there are *)
  laststr: String;  (* the last long name not found, for messages *)
  gen: INTEGER;  (* the long names MakeGen has made *)

(* The ELF hash of s, as _pjw: 32-bit, unsigned, the bytes as 0..255 *)
PROCEDURE Pjw*(s-: ARRAY OF CHAR): INTEGER;
VAR h, g: LONGINT; i: LONGINT;
BEGIN
  h := 0; i := 0;
  WHILE (i < LEN(s)) & (s[i] # 0X) DO
    h := (h * 16 + ORD(s[i])) MOD 100000000H;
    g := SYSTEM.VAL(LONGINT, SYSTEM.VAL(SYSTEM.SET64, h) * {28..31});
    IF g # 0 THEN
      h := SYSTEM.VAL(LONGINT,
        (SYSTEM.VAL(SYSTEM.SET64, h) / SYSTEM.VAL(SYSTEM.SET64, g DIV 1000000H))
        / SYSTEM.VAL(SYSTEM.SET64, g))
    END;
    INC(i)
  END;
  RETURN SHORT(h)
END Pjw;

(* The place of the long name s in the table, or -1 *)
PROCEDURE Find*(s-: ARRAY OF CHAR): INTEGER;
VAR e: Entry;
BEGIN
  e := map[Pjw(s) MOD 128];
  WHILE (e # NIL) & ~RoffStrings.Equal(had[e.n]^, s) DO e := e.link END;
  IF e = NIL THEN RETURN -1 ELSE RETURN e.n END
END Find;

(* Adds the long name s, not in the table, and gives its number *)
PROCEDURE Add*(s-: ARRAY OF CHAR): INTEGER;
VAR e: Entry; new: Names; i, h: INTEGER;
BEGIN
  IF hadn = LEN(had^) THEN
    NEW(new, LEN(had^) + 20);
    FOR i := 0 TO hadn - 1 DO new[i] := had[i] END;
    had := new
  END;
  had[hadn] := RoffStrings.New(s);
  h := Pjw(s) MOD 128;
  NEW(e); e.n := hadn; e.link := map[h]; map[h] := e;
  INC(hadn);
  RETURN MaxRq2 + hadn - 1
END Add;

(* The number of the name s, adding it if it is long and new (makerq) *)
PROCEDURE Make*(s-: ARRAY OF CHAR): INTEGER;
VAR n: INTEGER;
BEGIN
  (* makerq reads s[1] of an empty s; no caller gives one *)
  IF (LEN(s) < 1) OR (s[0] = 0X) THEN RETURN 0
  ELSIF (LEN(s) < 2) OR (s[1] = 0X) THEN RETURN ORD(s[0])
  ELSIF (LEN(s) < 3) OR (s[2] = 0X) THEN RETURN TroffChars.Pair(ORD(s[0]), ORD(s[1]))
  END;
  n := Find(s);
  IF n >= 0 THEN RETURN MaxRq2 + n ELSE RETURN Add(s) END
END Make;

(* The number of a new name of troff's own, 13X and a count, as
   makerq(NULL) makes for .als's and .rn's hidden copies *)
PROCEDURE MakeGen*(): INTEGER;
VAR s: ARRAY 16 OF CHAR; d: ARRAY 12 OF CHAR; i, j, t: INTEGER;
BEGIN
  INC(gen); t := gen; i := 0;
  REPEAT d[i] := CHR(ORD("0") + t MOD 10); t := t DIV 10; INC(i) UNTIL t = 0;
  s[0] := 0BX; j := 1;
  WHILE i > 0 DO DEC(i); s[j] := d[i]; INC(j) END;
  s[j] := 0X;
  RETURN Make(s)
END MakeGen;

(* The name of the number rq (macname): the last long name not found
   when rq < 0, "???" for a long one not in the table *)
PROCEDURE Name*(rq: INTEGER): String;
VAR s: String;
BEGIN
  IF rq < 0 THEN s := laststr
  ELSIF rq < MaxRq2 THEN
    NEW(s, 3);
    s[0] := CHR(rq MOD 128); s[1] := CHR(rq DIV 256 MOD 128); s[2] := 0X
  ELSIF rq - MaxRq2 < hadn THEN s := had[rq - MaxRq2]
  ELSE s := RoffStrings.New("???")
  END;
  RETURN s
END Name;

(* Keeps s, its first NC characters, as the last long name not found *)
PROCEDURE SetLast*(s-: ARRAY OF CHAR);
VAR n: LONGINT;
BEGIN
  n := RoffStrings.Length(s);
  IF n > NC THEN n := NC END;
  laststr := RoffStrings.Sub(s, 0, n)
END SetLast;

(* How many long names there are *)
PROCEDURE Count*(): INTEGER;
BEGIN
  RETURN hadn
END Count;

BEGIN
  lastrq := 0; hadn := 0; gen := 0;
  NEW(had, 20); laststr := RoffStrings.New("")
END TroffNames.
