MODULE TroffChars;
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
(* TroffChars: troff's character, tchar, a 64-bit word. From
   heirloom-doctools' troff/tdef.h: the codes troff gives its internal
   functions, the types of XFUNC, the flags, and the macros that read
   and set the fields; CDDL, as it is. Only this module knows the bit
   layout; everything else goes through it.

   A tchar is bits 63..0:
     63      ZBIT, zero width
     62..40  the size (sbits), 23 bits
     39..32  the font (fbits)
     31      BLBIT, an optional break
     30      COPYBIT, ADJBIT and TRANBIT, told apart by the code
     29      AUTOLIG, TAILBIT and SENTSP, told apart by where it is read
     28      DIBIT, written in a diversion
     23      NMOT, negative motion   } if MOT is set
     22      VMOT, vertical motion   }
     21      MOT, a motion; bits 20..0 (and 25..24, XMBITS) its amount
     20..0   the character code
   Bit 63 makes the word negative as a HUGEINT, so it is compared
   through the procedures here, never by < or >. As in the C, Cbits
   takes 22 bits, MOT among them, but SetCbits replaces only 21.

   The words are read and written as SYSTEM.SET64 (PLAN.md, "What the
   spikes showed"); SYSTEM.LSH shifts zeros in, as the C's shifts of
   the masked word do. *)

IMPORT SYSTEM;

CONST
  (* the codes of internal functions, below 040 *)
  Leader* = 1;  Imp* = 4;  Tab* = 9;  Rpt* = 12;  CharHt* = 13;
  Slant* = 14;  DrawFcn* = 15;
  Left* = 16;  Right* = 17;  Filler* = 18;  XOn* = 19;  Ohc* = 20;
  Cont* = 21;  Presc* = 22;  Unpad* = 23;  XPar* = 24;  Flss* = 25;
  WordSp* = 26;  Esc* = 27;  XOff* = 28;  HX* = 29;  FontPos* = 30;
  Stretch* = 31;

  (* the drawing functions, after DrawFcn *)
  DrawLine* = "l";  DrawCircle* = "c";  DrawCircleFi* = "C";
  DrawEllipse* = "e";  DrawEllipseFi* = "E";  DrawArc* = "a";
  DrawSpline* = "~";  DrawThickness* = "t";  DrawPolygon* = "p";
  DrawPolygonFi* = "P";

  (* XFunc, an extended function, with its type in the font bits *)
  XFunc* = 11;
  Anchor* = 1;  LinkOn* = 2;  LinkOff* = 3;  LetSp* = 4;  NLetSp* = 5;
  FldMark* = 6;  LetSh* = 7;  NLetSh* = 8;  Hyphed* = 9;  Olt* = 10;
  YOn* = 11;  CC* = 12;  RQ* = 13;  Char* = 18;  Indent* = 19;
  Penalty* = 20;  DPenal* = 21;  ULinkOn* = 22;  ULinkOff* = 23;
  (* nroff -Tansi's .cu, its words between them underlined by the
     terminal (TroffTerminal, PLAN.md, Phase 17.4) *)
  CuOn* = 24;  CuOff* = 25;
  (* nroff -Tansi's color, from \X'SetColor:...', its index in
     TroffTerminal's table in the low bits *)
  Color* = 26;

  (* the flags, as bit numbers *)
  Mot* = 21;  VMot* = 22;  NMot* = 23;
  ZBit* = 63;  BlBit* = 31;  CopyBit* = 30;  AdjBit* = 30;
  TranBit* = 30;  AutoLig* = 29;  TailBit* = 29;  SentSp* = 29;
  DiBit* = 28;

  MaxMot* = 7FFFFFH;  (* the largest motion, 23 bits *)
  XMShift = 3;

  ByteMask* = 0FFH;  Byte* = 8;

TYPE
  Tchar* = HUGEINT;

(* t as a set of bits *)
PROCEDURE Bits*(t: Tchar): SYSTEM.SET64;
BEGIN
  RETURN SYSTEM.VAL(SYSTEM.SET64, t)
END Bits;

(* the word of the bits s *)
PROCEDURE Word*(s: SYSTEM.SET64): Tchar;
BEGIN
  RETURN SYSTEM.VAL(Tchar, s)
END Word;

(* TRUE if t has flag bit b *)
PROCEDURE Has*(t: Tchar; b: INTEGER): BOOLEAN;
BEGIN
  RETURN b IN SYSTEM.VAL(SYSTEM.SET64, t)
END Has;

(* the set of bit b alone. Not {b}: a constructor whose elements are
   all variables is a SET, of 0..31, in poc *)
PROCEDURE Bit(b: INTEGER): SYSTEM.SET64;
BEGIN
  RETURN SYSTEM.VAL(SYSTEM.SET64, SYSTEM.LSH(SYSTEM.VAL(HUGEINT, 1), b))
END Bit;

(* t with flag bit b set *)
PROCEDURE With*(t: Tchar; b: INTEGER): Tchar;
BEGIN
  RETURN SYSTEM.VAL(Tchar, SYSTEM.VAL(SYSTEM.SET64, t) + Bit(b))
END With;

(* t with flag bit b cleared *)
PROCEDURE Without*(t: Tchar; b: INTEGER): Tchar;
BEGIN
  RETURN SYSTEM.VAL(Tchar, SYSTEM.VAL(SYSTEM.SET64, t) - Bit(b))
END Without;

(* sbits: the size, bits 62..40 *)
PROCEDURE Sbits*(t: Tchar): INTEGER;
BEGIN
  RETURN SHORT(SYSTEM.VAL(HUGEINT,
    SYSTEM.VAL(SYSTEM.SET64, SYSTEM.LSH(t, -40)) * {0..22}))
END Sbits;

(* fbits: the font, bits 39..32 *)
PROCEDURE Fbits*(t: Tchar): INTEGER;
BEGIN
  RETURN SHORT(SYSTEM.VAL(HUGEINT,
    SYSTEM.VAL(SYSTEM.SET64, SYSTEM.LSH(t, -32)) * {0..7}))
END Fbits;

(* sfbits: the size and the font, bits 62..32, as one number *)
PROCEDURE Sfbits*(t: Tchar): INTEGER;
BEGIN
  RETURN SHORT(SYSTEM.VAL(HUGEINT,
    SYSTEM.VAL(SYSTEM.SET64, SYSTEM.LSH(t, -32)) * {0..30}))
END Sfbits;

(* cbits: the code, bits 21..0, so MOT too *)
PROCEDURE Cbits*(t: Tchar): INTEGER;
BEGIN
  RETURN SHORT(SYSTEM.VAL(HUGEINT, SYSTEM.VAL(SYSTEM.SET64, t) * {0..21}))
END Cbits;

(* setsbits: t with the size s; as the C's, bits of s past 23 spill
   into ZBIT and beyond *)
PROCEDURE SetSbits*(t: Tchar; s: HUGEINT): Tchar;
BEGIN
  RETURN SYSTEM.VAL(Tchar, SYSTEM.VAL(SYSTEM.SET64, t) - {40..62}
    + SYSTEM.VAL(SYSTEM.SET64, SYSTEM.LSH(s, 40)))
END SetSbits;

(* setfbits: t with the font f *)
PROCEDURE SetFbits*(t: Tchar; f: HUGEINT): Tchar;
BEGIN
  RETURN SYSTEM.VAL(Tchar, SYSTEM.VAL(SYSTEM.SET64, t) - {32..39}
    + SYSTEM.VAL(SYSTEM.SET64, SYSTEM.LSH(f, 32)))
END SetFbits;

(* setsfbits: t with the size and font sf, as Sfbits gives them *)
PROCEDURE SetSfbits*(t: Tchar; sf: HUGEINT): Tchar;
BEGIN
  RETURN SYSTEM.VAL(Tchar, SYSTEM.VAL(SYSTEM.SET64, t) - {32..62}
    + SYSTEM.VAL(SYSTEM.SET64, SYSTEM.LSH(sf, 32)))
END SetSfbits;

(* setcbits: t with the code c; only bits 20..0 of t are cleared, and
   all of c is ORed in *)
PROCEDURE SetCbits*(t: Tchar; c: HUGEINT): Tchar;
BEGIN
  RETURN SYSTEM.VAL(Tchar, SYSTEM.VAL(SYSTEM.SET64, t) - {0..20}
    + SYSTEM.VAL(SYSTEM.SET64, c))
END SetCbits;

PROCEDURE IsMot*(t: Tchar): BOOLEAN;
BEGIN
  RETURN Mot IN SYSTEM.VAL(SYSTEM.SET64, t)
END IsMot;

(* isvmot and isnmot: only once IsMot is known *)
PROCEDURE IsVMot*(t: Tchar): BOOLEAN;
BEGIN
  RETURN VMot IN SYSTEM.VAL(SYSTEM.SET64, t)
END IsVMot;

PROCEDURE IsNMot*(t: Tchar): BOOLEAN;
BEGIN
  RETURN NMot IN SYSTEM.VAL(SYSTEM.SET64, t)
END IsNMot;

PROCEDURE IsZbit*(t: Tchar): BOOLEAN;
BEGIN
  RETURN ZBit IN SYSTEM.VAL(SYSTEM.SET64, t)
END IsZbit;

PROCEDURE IsBlbit*(t: Tchar): BOOLEAN;
BEGIN
  RETURN BlBit IN SYSTEM.VAL(SYSTEM.SET64, t)
END IsBlbit;

(* iscopy: a wide character in copy mode *)
PROCEDURE IsCopy*(t: Tchar): BOOLEAN;
  VAR s: SYSTEM.SET64;
BEGIN
  s := SYSTEM.VAL(SYSTEM.SET64, t);
  RETURN (CopyBit IN s) & ~(Mot IN s) & (s * {7..21} # {})
END IsCopy;

(* isadjspc: an adjusted space *)
PROCEDURE IsAdjSpc*(t: Tchar): BOOLEAN;
  VAR s: SYSTEM.SET64;
BEGIN
  s := SYSTEM.VAL(SYSTEM.SET64, t);
  RETURN (AdjBit IN s) & ~(Mot IN s) & (s * {7..21} = {})
    & (Cbits(t) # Filler)
END IsAdjSpc;

(* isadjmot: an adjusted motion *)
PROCEDURE IsAdjMot*(t: Tchar): BOOLEAN;
  VAR s: SYSTEM.SET64;
BEGIN
  s := SYSTEM.VAL(SYSTEM.SET64, t);
  RETURN (AdjBit IN s) & (Mot IN s)
END IsAdjMot;

(* istrans: a transparent filler *)
PROCEDURE IsTrans*(t: Tchar): BOOLEAN;
BEGIN
  RETURN (TranBit IN SYSTEM.VAL(SYSTEM.SET64, t)) & (Cbits(t) = Filler)
END IsTrans;

PROCEDURE IsLig*(t: Tchar): BOOLEAN;
BEGIN
  RETURN AutoLig IN SYSTEM.VAL(SYSTEM.SET64, t)
END IsLig;

(* istail: a newline marked for tail recursion, not a motion *)
PROCEDURE IsTail*(t: Tchar): BOOLEAN;
BEGIN
  RETURN SYSTEM.VAL(SYSTEM.SET64, t) * {TailBit, Mot, 1, 3}
    = {TailBit, 1, 3}
END IsTail;

PROCEDURE IsSentSp*(t: Tchar): BOOLEAN;
BEGIN
  RETURN SentSp IN SYSTEM.VAL(SYSTEM.SET64, t)
END IsSentSp;

PROCEDURE IsDi*(t: Tchar): BOOLEAN;
BEGIN
  RETURN DiBit IN SYSTEM.VAL(SYSTEM.SET64, t)
END IsDi;

(* ischar: a byte, with no other bit *)
PROCEDURE IsChar*(t: Tchar): BOOLEAN;
BEGIN
  RETURN SYSTEM.VAL(SYSTEM.SET64, t) * {8..63} = {}
END IsChar;

(* isxfunc: the extended function of type x *)
PROCEDURE IsXFunc*(t: Tchar; x: INTEGER): BOOLEAN;
BEGIN
  RETURN (Cbits(t) = XFunc) & (Fbits(t) = x)
END IsXFunc;

(* iscontrol: HX or FontPos *)
PROCEDURE IsControl*(c: INTEGER): BOOLEAN;
BEGIN
  RETURN (c = HX) OR (c = FontPos)
END IsControl;

(* absmot: a motion's amount, from bits 20..0 and 25..24 *)
PROCEDURE AbsMot*(t: Tchar): INTEGER;
  VAR s: SYSTEM.SET64;
BEGIN
  s := SYSTEM.VAL(SYSTEM.SET64, t);
  RETURN SHORT(SYSTEM.VAL(HUGEINT, s * {0..20}
    + SYSTEM.VAL(SYSTEM.SET64, SYSTEM.LSH(SYSTEM.VAL(HUGEINT,
      s * {24, 25}), -XMShift))))
END AbsMot;

(* sabsmot: the bits of a motion of n, bits 20..0 of n as they are and
   the rest moved up past MOT, VMOT and NMOT. For n above MaxMot the C
   calls moflo (with -x), which warns and gives SAbsMot(MaxMot); that
   is the caller's. *)
PROCEDURE SAbsMot*(n: HUGEINT): Tchar;
  VAR s: SYSTEM.SET64;
BEGIN
  s := SYSTEM.VAL(SYSTEM.SET64, n);
  RETURN SYSTEM.VAL(Tchar, s * {0..20} + SYSTEM.VAL(SYSTEM.SET64,
    SYSTEM.LSH(SYSTEM.VAL(HUGEINT, s - {0..20}), XMShift)))
END SAbsMot;

(* PAIR: a name of two characters, as one number *)
PROCEDURE Pair*(a, b: INTEGER): INTEGER;
BEGIN
  RETURN a + b * 256
END Pair;

END TroffChars.
