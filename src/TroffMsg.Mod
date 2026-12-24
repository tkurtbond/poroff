MODULE TroffMsg;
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
 * Copyright 2003 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "tdef.h	1.11	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)tdef.h	1.165 (gritter) 10/23/09
 *
 * Portions Copyright (c) 2014 Carsten Kunze <carsten.kunze@arcor.de>
 *)
(*
 * Copyright 2004 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "n1.c	1.25	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)n1.c	1.144 (gritter) 8/19/08
 *)
(*
 * Changes Copyright (c) 2014 Carsten Kunze <carsten.kunze at arcor.de>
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
(* TroffMsg: troff's messages and the classes of its warnings. From
   heirloom-doctools' troff/n1.c, errprint and verrprint, and tdef.h's
   enum warn, and ni.c's warn, WARN_FONT at first; CDDL, as they are.

   A message is "troff: " (the program's name, which RoffDiag gives),
   the text, then what the input layer adds: "; line N, file F" while a
   file is being read, "; page P" with -x, a newline, and the names of
   the macros being read, on a line of their own (stackdump). That
   layer is above this one, so it adds them through the two hooks,
   where and stack, which it sets (Phase 7.3); with neither set, a
   message is the name, the text and a newline.

   A message is built as RoffDiag's are: Begin, then RoffDiag's String,
   Int and the rest, then End.

   warn starts as WarnFont and WarnChar, where the C's starts as
   WarnFont alone, so that a character no font has is warned of, as
   groff warns of it, and Once lets each be warned of once: the user's
   #4a (PLAN.md, Phases 17.1 and 17.12). *)

IMPORT SYSTEM, RoffDiag;

CONST
  (* the classes of warnings, as bits of warn *)
  WarnNone* = 0;  WarnChar* = 1;  WarnNumber* = 2;  WarnBreak* = 4;
  WarnDelim* = 8;  WarnEl* = 16;  WarnScale* = 32;  WarnRange* = 64;
  WarnSyntax* = 128;  WarnDi* = 256;  WarnMac* = 512;  WarnReg* = 1024;
  WarnRightBrace* = 4096;  WarnMissing* = 8192;  WarnInput* = 16384;
  WarnEscape* = 32768;  WarnSpace* = 65536;  WarnFont* = 131072;
  WarnAll* = 2147481855;  (* all but WarnDi, WarnMac and WarnReg *)
  WarnW* = 2147483647;

  Buckets = 256;

TYPE
  Hook* = PROCEDURE;
  Seen = POINTER TO SeenDesc;
  SeenDesc = RECORD
    next: Seen;
    name: POINTER TO ARRAY OF CHAR
  END;

VAR
  warn*: INTEGER;  (* the classes warned of, as .warn and -w set them *)
  where*: Hook;  (* adds the line, the file and the page to a message *)
  stack*: Hook;  (* writes the macros being read, after a message *)
  seen: ARRAY Buckets OF Seen;  (* the names Once has been given *)

(* TRUE if troff warns of any of the classes c *)
PROCEDURE Warns*(c: INTEGER): BOOLEAN;
BEGIN
  RETURN SYSTEM.VAL(SET, warn) * SYSTEM.VAL(SET, c) # {}
END Warns;

(* TRUE the first time it is given name, FALSE after *)
PROCEDURE Once*(name-: ARRAY OF CHAR): BOOLEAN;
VAR h, i, n: INTEGER; p: Seen;
BEGIN
  h := 0; n := 0;
  WHILE (n < LEN(name)) & (name[n] # 0X) DO
    h := (h * 31 + ORD(name[n])) MOD Buckets; INC(n)
  END;
  p := seen[h];
  LOOP
    IF p = NIL THEN EXIT END;
    i := 0;
    WHILE (i < n) & (p.name[i] = name[i]) DO INC(i) END;
    IF (i = n) & (p.name[n] = 0X) THEN RETURN FALSE END;
    p := p.next
  END;
  NEW(p); NEW(p.name, n + 1);
  FOR i := 0 TO n - 1 DO p.name[i] := name[i] END;
  p.name[n] := 0X;
  p.next := seen[h]; seen[h] := p;
  RETURN TRUE
END Once;

(* Begins a message: "troff: " *)
PROCEDURE Begin*;
BEGIN
  RoffDiag.Begin
END Begin;

(* Ends a message begun by Begin, and writes it *)
PROCEDURE End*;
BEGIN
  IF where # NIL THEN where END;
  RoffDiag.Ln;
  RoffDiag.End;
  IF stack # NIL THEN stack END
END End;

(* A message of the text s alone *)
PROCEDURE Error*(s-: ARRAY OF CHAR);
BEGIN
  Begin; RoffDiag.String(s); End
END Error;

BEGIN
  warn := WarnFont + WarnChar; where := NIL; stack := NIL
END TroffMsg.
