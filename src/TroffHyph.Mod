MODULE TroffHyph;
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
(*	from OpenSolaris "n8.c	1.8	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)n8.c	1.44 (gritter) 9/26/10
 *)
(*
 * Copyright 1989 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "hytab.c	1.5	05/06/08 SMI"	*)
(*	from OpenSolaris "suftab.c	1.7	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)hytab.c	1.4 (gritter) 8/16/05
 * Sccsid @(#)suftab.c	1.4 (gritter) 8/16/05
 *)
(*
 * Copyright 2003 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "n5.c	1.10	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)n5.c	1.130 (gritter) 10/23/09
 *
 * Changes Copyright (c) 2014, 2015 Carsten Kunze <carsten.kunze at arcor.de>
 *
 * Portions Copyright (c) 2017 Roy Fisher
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
(* TroffHyph: troff's hyphenation, the classic one and .hylang's
   dictionaries. From n8.c: hyphen, punct, alph, caseht, casehw,
   exword, suffix, maplow, vowel, chkvow, digram, dilook, casehylang,
   addc and hyphenhnj; hytab.c's digram tables and suftab.c's
   suffixes; n5.c: casehy, casenh, casehlm, casehcode, caseshc,
   casehylen, casehc, caselpfx and casehypp; n4.c's registers .hy,
   .hlm, .hlc, .shc, .hylen, .lpfx, .hylang and .hypp to .hypp4.
   CDDL, as they are. The dictionaries themselves are TroffHnj's.

   hyphen marks a word's hyphen points in hyptr, first from .hw's
   words (exword), then from the suffixes it knows (suffix), and
   failing both from how likely a break is between each pair of
   letters (digram), which it takes if over .ht's threshold.

   The C is built with EUC, as the reference is: so a character from
   128 is a letter if Unicode says so (alph, through tr2un and glibc's
   iswalpha, here RoffCtype's), and an .hcode's code is taken as it is,
   not made lower case (maplow).

   maplow takes tr2un of an .hcode's code from 128 once, as alph does.
   The C takes it again (n8.c:425) of the Unicode code the first gave,
   reading that as a troff code, so different characters could get the
   same code: after .hcode x\(:a z\(:u and .hw pre-xlude, the
   reference broke "prezlude" as "pre-zlude" too, both x and z coming
   to -1. Fixed (the user's choice, 2026-12-09); it can't be tested
   until \( is read (setch, Phase 7.7).

   .hylang is an extension request: without .do xflag 3 the main loop
   never calls it, so the classic hyphenation applies.

   A word whose letters include one above U+FFFF, which addc can't
   put into the dictionary's bytes, was left without hyphen points in
   the C. Here (the user's choice #3b, 2026-12-11) the word is split
   at such letters and each part is hyphenated on its own.

   Memory bugs in the C, fixed (PLAN.md, decision 11):
   - digram and suffix put any number of hyphen points in hyptr, which
     holds NHYP (40); here, as exword and getword do, the last is
     written over once it is full.
   - dilook indexes its table by maplow's code less 'a', which with
     .hcode can be any code: one from A to Z is taken as its lower
     case here, any other gives no break (0). Its bxh table has one
     row, which the C reads as maplow('a'), past the table if .hcode
     maps a; here it is that row.
   - suffix indexes suftab by the word's last code, less 'a' once one
     from A to Z is made lower case: a code that .hcode makes a letter,
     outside a to z, read outside suftab; here it has no suffixes.
   - hyphenhnj's buffers held 12 * (wdend - wdstart) + 1 bytes, one
     too few for a word of one letter (its ending 0 was written past
     them), and with .hy 48 an empty part between two hyphens
     ("a--b") gave wdend < wdstart, a negative size, and a write
     through the null pointer malloc gave: the reference segfaults.
     Here the buffers are sized from the bytes the word needs, and an
     empty part is skipped.
   - casehw's first word list was not ended until a word was stored,
     so .hw alone left exword to read what malloc gave; here it is
     ended at once.
   - caselpfx skipped a leading '"' by leaving lpfx[0] unset, so the
     prefix began with what realloc gave; here the quote is left out
     and the rest begins at lpfx[0].
   - .hcode's growing to a code is as the C's, but tr2un, which reads
     the font's tables at any code, is here bounded (TroffFonts.Tr2un).

   casehw's "exception word list full." is the C's message when realloc
   fails, which here would halt; it is left out.

   hyptr holds 4 * a word index + the part of a ligature (TroffEnv), so
   0 is its NULL and also the point before word[0]. A point there is
   one exword can mark (.hw -word), when a word begins its buffer, as
   one does after .chomp; it is never used (movword passes the points
   at or before the word's start), so it is not stored. *)

IMPORT SYSTEM, RoffCtype, C := TroffChars, Dev := TroffDev, I := TroffInput,
  N := TroffNum, R := TroffRegs, E := TroffEnv,
  Cp := TroffCopy, Ma := TroffMacros, T := TroffMain, Msg := TroffMsg,
  Hnj := TroffHnj, RoffData, RoffDiag, RoffStrings, FT := TroffFontTab;

CONST
  Thresh = 160;  (* THRESH: digram's threshold, .ht's default *)
  HyBit2 = 31;  (* HY_BIT2: in .hw's words, a hyphen before *)
  (* suftab's entries: a first byte of these flags and the entry's
     length (with that byte) in its low 4 bits, then the letters
     before the list's own, the last first in the word, each with
     Mark (HY_BIT) where a hyphen goes before it *)
  Before = 80H;  (* a hyphen before the list's letter *)
  NoMark = 40H;  (* the hyphens are not marked: hyend only moves *)
  Stop = 20H;  (* no suffix may come before this one *)
  Mark = 80H;
  NSuf = 2137;  (* suftab's bytes *)
  Nl = 10;
  PenalScale = 1.0D0 / 50;  (* PENALSCALE *)

TYPE
  Tchar = C.Tchar;
  Table = ARRAY 26, 13 OF INTEGER;  (* hytab.c's, a nibble a letter *)

VAR
  thresh: INTEGER;  (* .ht's *)
  hbuf: E.Ints;  (* .hw's words, each ended by 0, the list by an empty
    one; HyBit2 set in a letter with a hyphen before it *)
  nexth: INTEGER;  (* in hbuf: where the next word goes *)
  hyend: INTEGER;  (* in the word: where suffix and digram look *)
  hyp: INTEGER;  (* in E.env.hyptr *)
  bxh, bxxh, xxh, xhx, hxx: Table;
  suf: ARRAY NSuf OF INTEGER;  (* suftab.c's lists, each ended by 0 *)
  sufstart: ARRAY 26 OF INTEGER;  (* each letter's list in suf, or -1 *)
  nsuf: INTEGER;  (* suf's bytes so far, as it is filled *)

(* The word *)

(* the word's character at q, 0 outside it (as the C's word is ended
   by a 0) *)
PROCEDURE W(q: INTEGER): Tchar;
BEGIN
  IF (E.env.word = NIL) OR (q < 0) OR (q >= LEN(E.env.word^)) THEN
    RETURN 0
  END;
  RETURN E.env.word[q]
END W;

PROCEDURE Bits(x: INTEGER): SET;
BEGIN
  RETURN SYSTEM.VAL(SET, x)
END Bits;

PROCEDURE Int(s: SET): INTEGER;
BEGIN
  RETURN SYSTEM.VAL(INTEGER, s)
END Int;

(* charout's character for a CHAR extended function *)
PROCEDURE Unchar(j: Tchar): Tchar;
BEGIN
  IF Ma.charOut # NIL THEN
    WHILE C.IsXFunc(j, C.Char) DO j := Ma.charOut(C.Sbits(j)) END
  END;
  RETURN j
END Unchar;

PROCEDURE Ligature(f, m: INTEGER): Ma.Codes;
BEGIN
  IF Ma.ligature = NIL THEN RETURN NIL END;
  RETURN Ma.ligature(f, m)
END Ligature;

PROCEDURE Letterish(u: INTEGER): BOOLEAN;
BEGIN
  IF E.env.hyext # 0 THEN RETURN RoffCtype.IsAlnum(u) END;
  RETURN RoffCtype.IsAlpha(u)
END Letterish;

(* alph: j is a letter, or with .hcode one. The C's precedence is
   kept: a motion is no letter from a to z, but is one from A to Z *)
PROCEDURE Alph*(j: Tchar): BOOLEAN;
VAR i, f, h: INTEGER;
BEGIN
  j := Unchar(j);
  i := C.Cbits(j); f := C.Fbits(j);
  IF ~C.IsMot(j) & (i < E.env.nhcode) & (E.env.hcode[i] # 0) THEN
    h := E.env.hcode[i];
    IF h >= 128 THEN h := Dev.dev.Tr2un(h, f) END;
    RETURN Letterish(h)
  ELSIF ~C.IsMot(j) & (i >= 128) THEN
    IF C.IsLig(j) & (E.env.hyext # 0) & (Ligature(f, i) # NIL) THEN
      RETURN TRUE
    END;
    h := Dev.dev.Tr2un(i, f);
    IF h = 17FH THEN h := ORD("s") END;  (* long s *)
    RETURN Letterish(h)
  END;
  RETURN ~C.IsMot(j) & (i >= ORD("a")) & (i <= ORD("z"))
    OR (i >= ORD("A")) & (i <= ORD("Z"))
    OR (E.env.hyext # 0) & (i >= ORD("0")) & (i <= ORD("9"))
END Alph;

(* punct: j is not a letter, nor the 0 that ends the word *)
PROCEDURE Punct(j: Tchar): BOOLEAN;
BEGIN
  RETURN ~((C.Cbits(j) = 0) OR Alph(j))
END Punct;

(* maplow: t's code for hyphenation: .hcode's, or the lower case *)
PROCEDURE Maplow(t: Tchar): INTEGER;
VAR i, f, h: INTEGER;
BEGIN
  t := Unchar(t);
  i := C.Cbits(t); f := C.Fbits(t);
  IF ~C.IsMot(t) & (i < E.env.nhcode) & (E.env.hcode[i] # 0) THEN
    h := E.env.hcode[i];
    (* tr2un once, as alph takes it: the C takes it again of what the
       first gave (n8.c:425), a Unicode code read as a troff one *)
    IF h >= 128 THEN h := Dev.dev.Tr2un(h, f) END;
    RETURN h
  ELSIF ~C.IsMot(t) & (i >= 128) THEN
    i := Dev.dev.Tr2un(i, f);
    IF i = 17FH THEN i := ORD("s") END;  (* long s *)
    IF RoffCtype.IsUpper(i) THEN i := RoffCtype.ToLower(i) END
  ELSIF (i >= ORD("A")) & (i <= ORD("Z")) THEN  (* ischar(i) && isupper(i) *)
    INC(i, ORD("a") - ORD("A"))
  END;
  RETURN i
END Maplow;

PROCEDURE Vowel(t: Tchar): BOOLEAN;
VAR c: INTEGER;
BEGIN
  c := Maplow(t);
  RETURN (c = ORD("a")) OR (c = ORD("e")) OR (c = ORD("i"))
    OR (c = ORD("o")) OR (c = ORD("u")) OR (c = ORD("y"))
END Vowel;

(* chkvow: the last vowel before w in the word, or Nil *)
PROCEDURE Chkvow(w: INTEGER): INTEGER;
BEGIN
  DEC(w);
  WHILE w >= E.env.wdstart DO
    IF Vowel(W(w)) THEN RETURN w END;
    DEC(w)
  END;
  RETURN E.Nil
END Chkvow;

(* a code from a to z, or A to Z, as 0 to 25; otherwise -1 *)
PROCEDURE Letter(c: INTEGER): INTEGER;
BEGIN
  IF (c >= ORD("A")) & (c <= ORD("Z")) THEN INC(c, ORD("a") - ORD("A")) END;
  IF (c >= ORD("a")) & (c <= ORD("z")) THEN RETURN c - ORD("a") END;
  RETURN -1
END Letter;

(* dilook, with a's row r of t *)
PROCEDURE DilookRow(r: INTEGER; b: Tchar; VAR t: Table): INTEGER;
VAR j, v: INTEGER;
BEGIN
  j := Letter(Maplow(b));
  IF (r < 0) OR (j < 0) THEN RETURN 0 END;
  v := t[r, j DIV 2];
  IF ~ODD(j) THEN v := v DIV 16 END;
  RETURN v MOD 16
END DilookRow;

(* dilook: how likely a break is near the letters a and b, by t *)
PROCEDURE Dilook(a, b: Tchar; VAR t: Table): INTEGER;
BEGIN
  RETURN DilookRow(Letter(Maplow(a)), b, t)
END Dilook;

(* a hyphen point before word[w] (or, kind from 1, between a
   ligature's parts) put at hyp; w Nil puts the C's NULL *)
PROCEDURE Add(w, kind: INTEGER);
BEGIN
  IF w = E.Nil THEN E.env.hyptr[hyp] := 0
  ELSIF 4 * w + kind = 0 THEN RETURN  (* never used: see the top *)
  ELSE E.env.hyptr[hyp] := 4 * w + kind
  END;
  INC(hyp);
  IF hyp > E.NHYP - 1 THEN hyp := E.NHYP - 1 END
END Add;

(* exword: the word, or it with a final s, is one of .hw's; its
   hyphens are marked *)
PROCEDURE Exword(): BOOLEAN;
VAR e, save, w, k, m, f: INTEGER; lig: Ma.Codes; mismatch: BOOLEAN;
BEGIN
  e := 0;
  LOOP
    save := e;
    IF (hbuf = NIL) OR (hbuf[e] = 0) THEN RETURN FALSE END;
    w := E.env.wdstart; mismatch := FALSE;
    WHILE ~mismatch & (hbuf[e] # 0) & (w <= hyend) DO
      m := C.Cbits(W(w)); f := C.Fbits(W(w));
      IF C.IsLig(W(w)) THEN lig := Ligature(f, m) ELSE lig := NIL END;
      IF lig # NIL THEN
        k := 0;
        WHILE ~mismatch & (k < LEN(lig^)) & (lig[k] # 0) DO
          IF Int(Bits(hbuf[e]) - {HyBit2}) = Maplow(lig[k]) THEN INC(e)
          ELSE mismatch := TRUE
          END;
          INC(k)
        END;
        IF ~mismatch THEN INC(w) END
      ELSIF Int(Bits(hbuf[e]) - {HyBit2}) = Maplow(W(w)) THEN
        INC(e); INC(w)
      ELSE mismatch := TRUE
      END
    END;
    IF hbuf[e] = 0 THEN
      IF (w - 1 = hyend)
          OR (w = E.env.wdend) & (Maplow(W(w)) = ORD("s")) THEN
        w := E.env.wdstart; e := save;
        WHILE hbuf[e] # 0 DO
          m := C.Cbits(W(w)); f := C.Fbits(W(w));
          IF C.IsLig(W(w)) THEN lig := Ligature(f, m) ELSE lig := NIL END;
          IF lig # NIL THEN
            k := 0;
            WHILE (k < LEN(lig^)) & (lig[k] # 0) DO
              IF HyBit2 IN Bits(hbuf[e]) THEN Add(w, k) END;
              INC(e); INC(k)
            END;
            DEC(e)
          ELSIF HyBit2 IN Bits(hbuf[e]) THEN Add(w, 0)
          END;
          INC(w); INC(e)
        END;
        RETURN TRUE
      END;
      INC(e)
    ELSE
      WHILE hbuf[e] # 0 DO INC(e) END;
      INC(e)
    END
  END
END Exword;

(* suffix: the hyphens of the suffixes the word ends with, in turn *)
PROCEDURE Suffix(): BOOLEAN;
VAR c: Tchar; i, n, s0, s, w: INTEGER; mark: BOOLEAN;
BEGIN
  LOOP
    c := W(hyend); i := C.Cbits(c);
    IF (i >= 128) OR ~Alph(c) THEN RETURN FALSE END;
    IF i < ORD("a") THEN INC(i, ORD("a") - ORD("A")) END;
    IF (i < ORD("a")) OR (i > ORD("z")) THEN RETURN FALSE END;
    s0 := sufstart[i - ORD("a")];
    IF s0 < 0 THEN RETURN FALSE END;
    LOOP  (* the entry the word ends with *)
      n := suf[s0] MOD 16;
      IF n = 0 THEN RETURN FALSE END;
      s := s0 + n - 1; w := hyend - 1;
      WHILE (s > s0) & (w >= E.env.wdstart)
          & (suf[s] MOD 128 = Maplow(W(w))) DO
        DEC(s); DEC(w)
      END;
      IF s = s0 THEN EXIT END;
      INC(s0, n)
    END;
    s := s0 + n - 1; w := hyend;
    mark := suf[s0] DIV Before MOD 2 = 1;
    LOOP
      IF mark THEN
        hyend := w - 1;
        IF suf[s0] DIV NoMark MOD 2 = 0 THEN
          IF Chkvow(w) = E.Nil THEN RETURN FALSE END;
          Add(w, 0)
        END
      END;
      IF s <= s0 THEN EXIT END;
      DEC(w); mark := suf[s] DIV Mark MOD 2 = 1; DEC(s)
    END;
    IF suf[s0] DIV Stop MOD 2 = 1 THEN RETURN FALSE END;
    IF Exword() THEN RETURN TRUE END
  END
END Suffix;

(* digram: between each two vowels, from the end, the likeliest break,
   if over the threshold *)
PROCEDURE Digram;
VAR w, nhyend, maxw, maxval, val: INTEGER;
BEGIN
  FOR w := E.env.wdstart TO E.env.wdend DO
    IF C.Cbits(W(w)) >= 128 THEN RETURN END
  END;
  maxw := E.Nil;
  LOOP
    w := Chkvow(hyend + 1);
    IF w = E.Nil THEN RETURN END;
    hyend := w;
    w := Chkvow(hyend);
    IF w = E.Nil THEN RETURN END;
    nhyend := w;
    maxval := 0;
    WHILE (w < hyend) & (w < E.env.wdend - 1) DO
      IF w = E.env.wdstart THEN val := DilookRow(0, W(w), bxh)
      ELSIF w = E.env.wdstart + 1 THEN val := Dilook(W(w - 1), W(w), bxxh)
      ELSE val := Dilook(W(w - 1), W(w), xxh)
      END;
      val := val * Dilook(W(w), W(w + 1), xhx);
      val := val * Dilook(W(w + 1), W(w + 2), hxx);
      IF val > maxval THEN maxval := val; maxw := w + 1 END;
      INC(w)
    END;
    hyend := nhyend;
    IF maxval > thresh THEN Add(maxw, 0) END
  END
END Digram;

(* The dictionary's hyphenation, with .hylang *)

PROCEDURE IsDigit(t: Tchar): BOOLEAN;
VAR c: INTEGER;
BEGIN
  c := C.Cbits(t);
  RETURN (c >= ORD("0")) & (c <= ORD("9"))
END IsDigit;

(* addc: the code m (or, m 0, word[wp]'s), with word[wp]'s size and
   font, put in cb at n as UTF-8 of its maplow, with distance in wpos
   for its first byte and -1000 for the others; FALSE for a code
   above U+FFFF, or not above 0, which isn't put *)
PROCEDURE AddC(m, wp, distance: INTEGER; VAR cb: ARRAY OF CHAR;
    VAR wpos: ARRAY OF INTEGER; VAR n: INTEGER): BOOLEAN;
VAR t: Tchar;
BEGIN
  IF m # 0 THEN t := C.SetSfbits(m, C.Sfbits(W(wp))) ELSE t := W(wp) END;
  m := Maplow(t);
  IF (m > 0) & (m <= 7FH) THEN
    cb[n] := CHR(m); wpos[n] := distance; INC(n)
  ELSIF (m >= 80H) & (m <= 7FFH) THEN
    cb[n] := CHR(m DIV 64 MOD 32 + 0C0H); wpos[n] := distance; INC(n);
    cb[n] := CHR(m MOD 64 + 80H); wpos[n] := -1000; INC(n)
  ELSIF (m >= 800H) & (m <= 0FFFFH) THEN
    cb[n] := CHR(m DIV 4096 MOD 16 + 0E0H); wpos[n] := distance; INC(n);
    cb[n] := CHR(m DIV 64 MOD 64 + 80H); wpos[n] := -1000; INC(n);
    cb[n] := CHR(m MOD 64 + 80H); wpos[n] := -1000; INC(n)
  ELSE RETURN FALSE
  END;
  RETURN TRUE
END AddC;

(* the dictionary's breaks in word[from .. to], whose bytes, as AddC
   puts them, n at most *)
PROCEDURE HnjPart(from, to, n: INTEGER);
VAR cb, hb: POINTER TO ARRAY OF CHAR; wpos: E.Ints;
  wp, i, j, k, m, f: INTEGER; lig: Ma.Codes;
BEGIN
  NEW(cb, n + 1); NEW(hb, n + 1); NEW(wpos, n + 1);
  j := 0;
  FOR wp := from TO to DO
    m := C.Cbits(W(wp)); f := C.Fbits(W(wp));
    IF C.IsLig(W(wp)) THEN lig := Ligature(f, m) ELSE lig := NIL END;
    IF lig # NIL THEN
      i := 0;
      WHILE (i < LEN(lig^)) & (lig[i] # 0) DO
        IF i = 0 THEN k := wp ELSE k := -i END;
        IF ~AddC(lig[i], wp, k, cb^, wpos^, j) THEN RETURN END;
        INC(i)
      END
    ELSIF ~AddC(0, wp, wp, cb^, wpos^, j) THEN RETURN
    END
  END;
  cb[j] := 0X; wpos[j] := -1000;
  Hnj.Hyphenate(E.env.dicthnj(Hnj.Dict), cb^, j, hb^);
  k := from;
  FOR i := 0 TO j - 1 DO
    IF wpos[i + 1] >= 0 THEN k := wpos[i + 1] END;
    IF ODD(ORD(hb[i]) - ORD("0")) & (wpos[i + 1] >= -3) THEN
      IF wpos[i + 1] >= 0 THEN Add(wpos[i + 1], 0)
      ELSE Add(k, -wpos[i + 1])
      END
    END
  END
END HnjPart;

(* the bytes AddC may put for word[wp], at most *)
PROCEDURE Bytes(wp: INTEGER): INTEGER;
VAR lig: Ma.Codes;
BEGIN
  IF C.IsLig(W(wp)) THEN
    lig := Ligature(C.Fbits(W(wp)), C.Cbits(W(wp)));
    IF lig # NIL THEN RETURN 3 * SHORT(LEN(lig^)) END
  END;
  RETURN 3
END Bytes;

(* hyphenhnj: the dictionary's breaks in word[wdstart .. wdend].
   A character whose code is above U+FFFF (#3b) splits it: each part
   on either side, if it is long enough, is hyphenated alone, as groff
   takes such a character for a non-letter; the C gave the word no
   breaks. Its buffers are as long as the word needs (decision 11). *)
PROCEDURE HyphenHnj;
VAR wp, from, n, m: INTEGER; lig: Ma.Codes; big: BOOLEAN;

  PROCEDURE Part(to: INTEGER);
  BEGIN
    IF (from <= to)
        & ((E.env.wdhyf DIV 16 MOD 4 # 0) OR (from + 3 <= to)) THEN
      HnjPart(from, to, n)
    END
  END Part;

BEGIN
  from := E.env.wdstart; n := 0;
  FOR wp := E.env.wdstart TO E.env.wdend DO
    big := FALSE;
    IF C.IsLig(W(wp)) THEN
      lig := Ligature(C.Fbits(W(wp)), C.Cbits(W(wp)))
    ELSE lig := NIL
    END;
    IF lig = NIL THEN big := Maplow(W(wp)) > 0FFFFH
    ELSE
      m := 0;
      WHILE ~big & (m < LEN(lig^)) & (lig[m] # 0) DO
        big := Maplow(C.SetSfbits(lig[m], C.Sfbits(W(wp)))) > 0FFFFH;
        INC(m)
      END
    END;
    IF big THEN Part(wp - 1); from := wp + 1; n := 0
    ELSE INC(n, Bytes(wp))
    END
  END;
  Part(E.env.wdend)
END HyphenHnj;

(* hyphen's branch with .hylang: each part of the word between its
   hyphens and em dashes, from its first letter to the letter before
   its next non-letter or digit, hyphenated by .hw's words or by the
   dictionary, with a hyphen point after each hyphen or em dash *)
PROCEDURE HyphenDict;
VAR i, c, ws, we: INTEGER;
BEGIN
  ws := E.env.wdstart; we := E.env.wdend;
  i := ws;
  LOOP
    c := C.Cbits(W(i));
    IF (c = ORD("-")) OR (c = FT.cEmdash) OR (i = we) THEN
      WHILE (E.env.wdstart <= i)
          & (Punct(W(E.env.wdstart)) OR IsDigit(W(E.env.wdstart))) DO
        INC(E.env.wdstart)
      END;
      E.env.wdend := E.env.wdstart;
      WHILE (E.env.wdend <= i) & Alph(W(E.env.wdend))
          & ~IsDigit(W(E.env.wdend)) DO
        INC(E.env.wdend)
      END;
      DEC(E.env.wdend); hyend := E.env.wdend;
      IF ((E.env.wdhyf DIV 16 MOD 4 # 0)
          OR (E.env.wdstart + 3 <= E.env.wdend)) & ~Exword() THEN
        HyphenHnj
      END;
      E.env.wdstart := i + 1;
      IF i < we THEN Add(i + 1, 0) END
    END;
    IF i > we THEN EXIT END;
    INC(i)
  END;
  E.env.wdstart := ws; E.env.wdend := we
END HyphenDict;

(* hyphen: the hyphen points of the word at wp, in E.env.hyptr, in
   order and ended by 0, if it is a word: letters, with only
   punctuation around them *)
PROCEDURE Hyphen*(wp: INTEGER);
VAR i, j, x: INTEGER;
BEGIN
  i := wp;
  WHILE Punct(W(i)) DO INC(i) END;
  IF ~Alph(W(i)) THEN RETURN END;
  E.env.wdstart := i; INC(i);
  WHILE (E.env.hyext # 0) & (W(i) # 0) OR (E.env.hyext = 0) & Alph(W(i)) DO
    INC(i)
  END;
  E.env.wdend := i - 1; hyend := i - 1;
  WHILE Punct(W(i)) DO INC(i) END;
  IF W(i) # 0 THEN RETURN END;
  IF (E.env.wdhyf DIV 16 MOD 4 = 0)  (* 060 *)
      & (E.env.wdend - E.env.wdstart - (E.env.hylen - 1) < 0) THEN
    RETURN
  END;
  hyp := 0; E.env.hyptr[0] := 0;
  E.env.hyoff := 2;
  IF E.env.dicthnj # NIL THEN HyphenDict
  ELSIF ~Exword() & ~Suffix() THEN Digram
  END;
  E.env.hyptr[hyp] := 0;
  IF E.env.hyptr[0] # 0 THEN  (* a bubble sort, as the C's *)
    REPEAT
      j := 0; i := 1;
      WHILE (i < E.NHYP) & (E.env.hyptr[i] # 0) DO
        IF E.env.hyptr[i - 1] > E.env.hyptr[i] THEN
          INC(j);
          x := E.env.hyptr[i];
          E.env.hyptr[i] := E.env.hyptr[i - 1];
          E.env.hyptr[i - 1] := x
        END;
        INC(i)
      END
    UNTIL j = 0
  END
END Hyphen;

(* The requests *)

(* growhbuf *)
PROCEDURE GrowHbuf;
VAR n: E.Ints; i: INTEGER;
BEGIN
  IF hbuf = NIL THEN NEW(n, 4); i := 0
  ELSE
    NEW(n, LEN(hbuf^) + 4);
    FOR i := 0 TO SHORT(LEN(hbuf^)) - 1 DO n[i] := hbuf[i] END;
    i := SHORT(LEN(hbuf^))
  END;
  WHILE i < LEN(n^) DO n[i] := 0; INC(i) END;
  hbuf := n
END GrowHbuf;

(* .hw: words, with - where they may be hyphenated *)
PROCEDURE CaseHw;
VAR t: Tchar; i, j: INTEGER; hy, first: BOOLEAN;
BEGIN
  INC(I.lgf);
  IF hbuf = NIL THEN GrowHbuf; nexth := 0 END;
  hy := FALSE; first := TRUE;
  WHILE ~I.Skip(first) DO
    first := FALSE;
    j := nexth;
    IF j >= LEN(hbuf^) - 2 THEN GrowHbuf END;
    LOOP
      t := I.Getch();
      IF I.abandoned THEN RETURN END;
      IF ~C.IsMot(t) THEN
        i := C.Cbits(t);
        IF (i = ORD(" ")) OR (i = Nl) THEN
          hbuf[j] := 0; INC(j);
          nexth := j; hbuf[j] := 0;
          IF i = Nl THEN RETURN END;
          EXIT
        ELSIF i = ORD("-") THEN hy := TRUE
        ELSE
          hbuf[j] := Maplow(t);
          IF hy THEN hbuf[j] := Int(Bits(hbuf[j]) + {HyBit2}) END;
          INC(j); hy := FALSE;
          IF j >= LEN(hbuf^) - 2 THEN GrowHbuf END
        END
      END
    END
  END
END CaseHw;

(* .ht: digram's threshold *)
PROCEDURE CaseHt;
BEGIN
  thresh := Thresh;
  IF I.Skip(FALSE) THEN RETURN END;
  INC(N.noscale);
  thresh := N.Hatoi();
  N.noscale := 0
END CaseHt;

PROCEDURE CaseHy;
VAR i: INTEGER;
BEGIN
  E.env.hyf := 1;
  IF I.Skip(FALSE) THEN RETURN END;
  INC(N.noscale);
  i := N.Hatoi();
  N.noscale := 0;
  IF N.nonumb THEN RETURN END;
  IF i < 0 THEN i := 0 END;
  E.env.hyf := i
END CaseHy;

PROCEDURE CaseNh;
BEGIN
  E.env.hyf := 0
END CaseNh;

(* .hlm: how many lines in a row may end with a hyphen *)
PROCEDURE CaseHlm;
VAR i: INTEGER;
BEGIN
  IF ~I.Skip(FALSE) THEN
    INC(N.noscale);
    i := N.Hatoi();
    N.noscale := 0;
    IF ~N.nonumb THEN E.env.hlm := i END
  ELSE E.env.hlm := -1
  END
END CaseHlm;

(* .hcode: pairs, the second the code hyphenation takes the first as *)
PROCEDURE CaseHcode;
VAR c, d: Tchar; k, n: INTEGER; h: E.Ints;
BEGIN
  INC(I.lgf);
  IF I.Skip(TRUE) THEN RETURN END;
  REPEAT
    c := I.Getch();
    IF I.abandoned OR I.Skip(TRUE) THEN RETURN END;
    d := I.Getch();
    IF I.abandoned THEN RETURN END;
    IF (c # 0) & (d # 0) & ~C.IsMot(c) & ~C.IsMot(d) THEN
      k := C.Cbits(c);
      IF k >= E.env.nhcode THEN
        NEW(h, k + 1);
        FOR n := 0 TO E.env.nhcode - 1 DO h[n] := E.env.hcode[n] END;
        FOR n := E.env.nhcode TO k DO h[n] := 0 END;
        E.env.hcode := h; E.env.nhcode := k + 1
      END;
      E.env.hcode[k] := C.Cbits(d)
    END
  UNTIL I.Skip(FALSE)
END CaseHcode;

(* .shc: the hyphen character; the C keeps it in an int *)
PROCEDURE CaseShc;
VAR t: Tchar;
BEGIN
  IF I.Skip(FALSE) THEN E.env.shc := 0
  ELSE
    t := I.Getch() MOD 100000000H;
    IF t >= 80000000H THEN DEC(t, 100000000H) END;
    E.env.shc := SHORT(t)
  END
END CaseShc;

PROCEDURE CaseHylen;
VAR n: INTEGER;
BEGIN
  IF I.Skip(FALSE) THEN E.env.hylen := 5
  ELSE
    n := N.Hatoi();
    IF ~N.nonumb THEN E.env.hylen := n END
  END
END CaseHylen;

(* .hc: the hyphenation character, \% by default *)
PROCEDURE CaseHc;
BEGIN
  E.env.ohc := Cp.Chget(C.Ohc)
END CaseHc;

(* .lpfx: what each line begins with, to the end of the line, a
   leading " left out *)
PROCEDURE CaseLpfx;
VAR n, k: INTEGER; c: Tchar; p, q: E.Tchars;
BEGIN
  IF I.Skip(FALSE) THEN E.env.lpfx := NIL; E.env.nlpfx := 0
  ELSE
    NEW(p, 10); n := 0;
    LOOP
      c := I.Getch();
      IF I.nlflg OR I.abandoned THEN EXIT END;
      IF (n > 0) OR (C.Cbits(c) # ORD('"')) THEN
        IF n + 1 >= LEN(p^) THEN
          NEW(q, LEN(p^) + 10);
          FOR k := 0 TO n - 1 DO q[k] := p[k] END;
          p := q
        END;
        p[n] := c; INC(n)
      END
    END;
    p[n] := 0;
    E.env.lpfx := p; E.env.nlpfx := SHORT(LEN(p^))
  END
END CaseLpfx;

(* .hylang name: hyphenation by the dictionary HYPDIR/hyph_name.dic,
   or the file name if it has a "/" in it; with no name, the classic
   hyphenation. The C freed the old name, which .evc may have shared
   with another environment, which then read it freed (decision 11);
   here a name is never changed, only replaced. *)
PROCEDURE CaseHylang;
VAR c, n, k: INTEGER; name, q, path: RoffStrings.String; slash: BOOLEAN;
  d: Hnj.Dict;
BEGIN
  E.env.dicthnj := NIL; E.env.hylang := NIL; E.env.hyext := 0;
  IF I.Skip(FALSE) THEN END;
  NEW(name, 8); n := 0; slash := FALSE;
  REPEAT
    c := I.Getach();
    IF n >= LEN(name^) THEN
      NEW(q, 2 * LEN(name^));
      FOR k := 0 TO n - 1 DO q[k] := name[k] END;
      name := q
    END;
    name[n] := CHR(c); INC(n);
    IF c = ORD("/") THEN slash := TRUE END
  UNTIL c = 0;
  IF n = 1 THEN RETURN END;
  IF slash THEN path := name
  ELSE
    path := RoffStrings.Concat3(RoffData.hypDir^, "/hyph_", name^);
    path := RoffStrings.Concat(path^, ".dic")
  END;
  d := Hnj.Load(path^);
  IF d = NIL THEN
    Msg.Begin; RoffDiag.String("Can't load "); RoffDiag.String(path^);
    Msg.End
  ELSE
    E.env.hylang := RoffStrings.New(name^); E.env.dicthnj := d;
    E.env.hyext := 1
  END
END CaseHylang;

(* .hypp p1 p2 p3 p4: the penalties of hyphenating, each scaled as a
   penalty is; those left out are 0, one not a number left as it was *)
PROCEDURE CaseHypp;
VAR t: REAL;
BEGIN
  IF I.Skip(FALSE) THEN
    E.env.hypp := 0; E.env.hypp2 := 0; E.env.hypp3 := 0; E.env.hypp4 := 0;
    RETURN
  END;
  t := N.Atop(); IF ~N.nonumb THEN E.env.hypp := t END;
  IF I.Skip(FALSE) THEN
    E.env.hypp2 := 0; E.env.hypp3 := 0; E.env.hypp4 := 0; RETURN
  END;
  t := N.Atop(); IF ~N.nonumb THEN E.env.hypp2 := t END;
  IF I.Skip(FALSE) THEN E.env.hypp3 := 0; E.env.hypp4 := 0; RETURN END;
  t := N.Atop(); IF ~N.nonumb THEN E.env.hypp3 := t END;
  IF I.Skip(FALSE) THEN E.env.hypp4 := 0; RETURN END;
  t := N.Atop(); IF ~N.nonumb THEN E.env.hypp4 := t END
END CaseHypp;

(* The registers *)

PROCEDURE RegHy(VAR v: R.Value); BEGIN v.i := E.env.hyf END RegHy;
PROCEDURE RegHlm(VAR v: R.Value); BEGIN v.i := E.env.hlm END RegHlm;
PROCEDURE RegHlc(VAR v: R.Value); BEGIN v.i := E.env.hlc END RegHlc;
PROCEDURE RegHylen(VAR v: R.Value); BEGIN v.i := E.env.hylen END RegHylen;

PROCEDURE RegShc(VAR v: R.Value);
BEGIN
  v.kind := R.Text;
  IF E.env.shc # 0 THEN R.Put(v.text, E.env.shc)
  ELSE R.Put(v.text, FT.cHyphen)
  END
END RegShc;

PROCEDURE RegLpfx(VAR v: R.Value);
VAR k: INTEGER;
BEGIN
  v.kind := R.Text;
  IF E.env.lpfx # NIL THEN
    k := 0;
    WHILE (k < LEN(E.env.lpfx^)) & (E.env.lpfx[k] # 0) DO
      R.Put(v.text, E.env.lpfx[k]); INC(k)
    END
  END
END RegLpfx;

PROCEDURE RegHylang(VAR v: R.Value);
VAR k: INTEGER;
BEGIN
  v.kind := R.Text;
  IF E.env.hylang # NIL THEN
    k := 0;
    WHILE E.env.hylang[k] # 0X DO
      R.Put(v.text, ORD(E.env.hylang[k])); INC(k)
    END
  END
END RegHylang;

(* a penalty as .hypp gave it: the C's hypp / PENALSCALE *)
PROCEDURE Penalty(p: REAL; VAR v: R.Value);
BEGIN
  v.kind := R.Real; v.r := SHORT(p / PenalScale)
END Penalty;

PROCEDURE RegHypp(VAR v: R.Value); BEGIN Penalty(E.env.hypp, v) END RegHypp;
PROCEDURE RegHypp2(VAR v: R.Value); BEGIN Penalty(E.env.hypp2, v) END RegHypp2;
PROCEDURE RegHypp3(VAR v: R.Value); BEGIN Penalty(E.env.hypp3, v) END RegHypp3;
PROCEDURE RegHypp4(VAR v: R.Value); BEGIN Penalty(E.env.hypp4, v) END RegHypp4;

PROCEDURE Init*;
BEGIN
  T.Set("hy", CaseHy); T.Set("nh", CaseNh); T.Set("hw", CaseHw);
  T.Set("ht", CaseHt); T.Set("hlm", CaseHlm); T.Set("hcode", CaseHcode);
  T.Set("shc", CaseShc); T.Set("hylen", CaseHylen); T.Set("hc", CaseHc);
  T.Set("lpfx", CaseLpfx); T.Set("hylang", CaseHylang);
  T.Set("hypp", CaseHypp);
  R.Enter(".hy", RegHy); R.Enter(".hlm", RegHlm); R.Enter(".hlc", RegHlc);
  R.Enter(".hylen", RegHylen); R.Enter(".shc", RegShc);
  R.Enter(".lpfx", RegLpfx); R.Enter(".hylang", RegHylang);
  R.Enter(".hypp", RegHypp); R.Enter(".hypp2", RegHypp2);
  R.Enter(".hypp3", RegHypp3); R.Enter(".hypp4", RegHypp4)
END Init;

(* The tables *)

(* row r of t, from s's hex digits, two a byte *)
PROCEDURE Row(VAR t: Table; r: INTEGER; s: ARRAY OF CHAR);
VAR k: INTEGER;

  PROCEDURE Hex(ch: CHAR): INTEGER;
  BEGIN
    IF ch <= "9" THEN RETURN ORD(ch) - ORD("0") END;
    RETURN ORD(ch) - ORD("A") + 10
  END Hex;

BEGIN
  FOR k := 0 TO 12 DO t[r, k] := Hex(s[2 * k]) * 16 + Hex(s[2 * k + 1]) END
END Row;

PROCEDURE Begin(l: CHAR);
BEGIN
  sufstart[ORD(l) - ORD("a")] := nsuf
END Begin;

(* an entry: flags, then its letters, each after a - marked *)
PROCEDURE Suf(flags: INTEGER; s: ARRAY OF CHAR);
VAR h, k, n: INTEGER;
BEGIN
  h := nsuf; INC(nsuf); n := 1; k := 0;
  WHILE s[k] # 0X DO
    IF s[k] = "-" THEN INC(k); suf[nsuf] := ORD(s[k]) + Mark
    ELSE suf[nsuf] := ORD(s[k])
    END;
    INC(nsuf); INC(n); INC(k)
  END;
  suf[h] := flags + n
END Suf;

PROCEDURE End;
BEGIN
  suf[nsuf] := 0; INC(nsuf)
END End;

PROCEDURE Tables;
VAR k: INTEGER;
BEGIN
  FOR k := 0 TO 25 DO sufstart[k] := -1 END;
  nsuf := 0;
  Row(bxh, 0, "30002000200000200000200020");
  Row(hxx, 0, "06222153111433220223110112");
  Row(hxx, 1, "60008003B006007007006000D0");
  Row(hxx, 2, "90007005A008004006008000D0");
  Row(hxx, 3, "A0005003600000A00800900070");
  Row(hxx, 4, "22132120201223211834110021");
  Row(hxx, 5, "40006000900600600300800000");
  Row(hxx, 6, "800050029008007006006000D0");
  Row(hxx, 7, "10001000100000100000100000");
  Row(hxx, 8, "23733524122344223166310007");
  Row(hxx, 9, "40006000200000400000500000");
  Row(hxx, 10, "60002009300401500300600020");
  Row(hxx, 11, "800040006000006000006000A0");
  Row(hxx, 12, "800060007000009000006000A0");
  Row(hxx, 13, "800060007000009000003000A0");
  Row(hxx, 14, "11232151201322036222310112");
  Row(hxx, 15, "50006008600800600200500050");
  Row(hxx, 16, "00000000F00000000000700000");
  Row(hxx, 17, "40002005500000400000300060");
  Row(hxx, 18, "60204001A02100A20002600040");
  Row(hxx, 19, "A0005002800000D00700A000E0");
  Row(hxx, 20, "41112110200522510211810010");
  Row(hxx, 21, "70004000600000700600900060");
  Row(hxx, 22, "60001001100000400100C00000");
  Row(hxx, 23, "00000000000000000000000000");
  Row(hxx, 24, "46212067200033210142700202");
  Row(hxx, 25, "C000200F600F00A00000600050");
  Row(bxxh, 0, "05686B3232A66A576683C80F86");
  Row(bxxh, 1, "40005000600000400000500030");
  Row(bxxh, 2, "40002000300000300000900020");
  Row(bxxh, 3, "40005000800000400000600030");
  Row(bxxh, 4, "23622660326788592646A60F49");
  Row(bxxh, 5, "30001000300000200000400000");
  Row(bxxh, 6, "30002000200000200000400020");
  Row(bxxh, 7, "40004000400000200000400060");
  Row(bxxh, 8, "362565600038FF185843030F06");
  Row(bxxh, 9, "20002000100000200000400000");
  Row(bxxh, 10, "80001000600000500000500020");
  Row(bxxh, 11, "50002000300000300000700020");
  Row(bxxh, 12, "50002000500000200000700020");
  Row(bxxh, 13, "50001000600000500000600020");
  Row(bxxh, 14, "29566860308866060675030FA4");
  Row(bxxh, 15, "50002000700000600000300060");
  Row(bxxh, 16, "00000000000000000000000000");
  Row(bxxh, 17, "60006000300000400000600010");
  Row(bxxh, 18, "50001000300000300000300020");
  Row(bxxh, 19, "60001000400000600000600010");
  Row(bxxh, 20, "38552972504556440624000F2A");
  Row(bxxh, 21, "60001000600000300000300020");
  Row(bxxh, 22, "10000000100000000000000030");
  Row(bxxh, 23, "600070008000006000000000A0");
  Row(bxxh, 24, "35223080008892660684900A03");
  Row(bxxh, 25, "A00010005000008000008000A0");
  Row(xhx, 0, "1A6622473E4222668228060029");
  Row(xhx, 1, "1EFF2F0B2FF6FF2F01FF2F0020");
  Row(xhx, 2, "1FFF10004012FF2FF24E40000F");
  Row(xhx, 3, "2FFF2F195FF3FF1FF2B83F004F");
  Row(xhx, 4, "3C620A9E3E553375E126270014");
  Row(xhx, 5, "100F3DFF2001FF0F0184100020");
  Row(xhx, 6, "2F0F2FE060F2CC4F03C240002F");
  Row(xhx, 7, "2FEF3F0F40F6CC2FE2E61F0030");
  Row(xhx, 8, "AA653A6FFF7533367428F300F2");
  Row(xhx, 9, "000010001000000F0000100000");
  Row(xhx, 10, "4F0F9FFF80EC554804AF0000C0");
  Row(xhx, 11, "2FF72CEF6F8ECC4C8FEB2B002F");
  Row(xhx, 12, "3F8B3F3F7FCFFF4CFFEA3F003E");
  Row(xhx, 13, "3F8B3F3F6F7FFF2CFFEA4F003D");
  Row(xhx, 14, "5598358E2F363327E55609001B");
  Row(xhx, 15, "2FFF29F050F1BB2E01AE2F0030");
  Row(xhx, 16, "00000000000000000000000000");
  Row(xhx, 17, "3EC82EC85F7CBB2DDDB61B006D");
  Row(xhx, 18, "3F6F2FF02F3322143F86100020");
  Row(xhx, 19, "2F1F3FF040F5FF1FF27E280016");
  Row(xhx, 20, "7766224A3F4832ACF62AFF0073");
  Row(xhx, 21, "300020005000FF300A001F00AF");
  Row(xhx, 22, "1F9A6FF12003550801AE0000E0");
  Row(xhx, 23, "FFFFFFFFFFFFFFFFFFFFFF0FBF");
  Row(xhx, 24, "ABCDAF8EFF8666C6F9569A0004");
  Row(xhx, 25, "2F0A40F070F00020000F6F007E");
  Row(xxh, 0, "25686C7222A688676A43980F86");
  Row(xxh, 1, "40002000600000400011500F30");
  Row(xxh, 2, "4000200260D000300001900F20");
  Row(xxh, 3, "40015001A10000400010600F30");
  Row(xxh, 4, "13722662128788592A46A80F48");
  Row(xxh, 5, "3000220070000020008A400F00");
  Row(xxh, 6, "60002002600000500020500F20");
  Row(xxh, 7, "40004000600111600026400F60");
  Row(xxh, 8, "36251581105866185843150F06");
  Row(xxh, 9, "40002000100000200000800F00");
  Row(xxh, 10, "80001001600000600000500F20");
  Row(xxh, 11, "50162210607122630012720F20");
  Row(xxh, 12, "51223010608000530011900F21");
  Row(xxh, 13, "51223050608000530011700F21");
  Row(xxh, 14, "29566861308866361675160FA7");
  Row(xxh, 15, "50002003700000600011400F60");
  Row(xxh, 16, "00000000800000000000000F00");
  Row(xxh, 17, "61135220706322620027630F10");
  Row(xxh, 18, "50002006603000610016400F20");
  Row(xxh, 19, "60001007400000600001600F10");
  Row(xxh, 20, "48552972505557440644000F2A");
  Row(xxh, 21, "60002000700000600000300F00");
  Row(xxh, 22, "2005100020CB99180060000F2E");
  Row(xxh, 23, "60007000800000600000000FA0");
  Row(xxh, 24, "35223020008699660694900F04");
  Row(xxh, 25, "A0001000600000900000800F61");
  Begin("a");
  Suf(0, "-t");  (* -TA *)
  Suf(0, "-s");  (* -SA *)
  Suf(0, "-tr");  (* -TRA *)
  Suf(0, "-dr");  (* -DRA *)
  Suf(0, "-br");  (* -BRA *)
  Suf(0, "-p");  (* -PA *)
  Suf(0, "-n");  (* -NA *)
  Suf(0, "-m");  (* -MA *)
  Suf(0, "-pl");  (* -PLA *)
  Suf(0, "-l");  (* -LA *)
  Suf(0, "-k");  (* -KA *)
  Suf(0, "-th");  (* -THA *)
  Suf(0, "-sh");  (* -SHA *)
  Suf(0, "-g");  (* -GA *)
  Suf(0, "-d");  (* -DA *)
  Suf(0, "-c");  (* -CA *)
  Suf(0, "-b");  (* -BA *)
  End;
  Begin("c");
  Suf(0, "et-i");  (* ET-IC *)
  Suf(0, "al-is-ti");  (* AL-IS-TIC *)
  Suf(0, "s-ti");  (* S-TIC *)
  Suf(0, "p-ti");  (* P-TIC *)
  Suf(0, "-lyt-i");  (* -LYT-IC *)
  Suf(0, "ot-i");  (* OT-IC *)
  Suf(0, "an-ti");  (* AN-TIC *)
  Suf(0, "n-ti");  (* N-TIC *)
  Suf(0, "c-ti");  (* C-TIC *)
  Suf(0, "at-i");  (* AT-IC *)
  Suf(0, "h-ni");  (* H-NIC *)
  Suf(0, "n-i");  (* N-IC *)
  Suf(0, "m-i");  (* M-IC *)
  Suf(0, "l-li");  (* L-LIC *)
  Suf(0, "b-li");  (* B-LIC *)
  Suf(0, "-cli");  (* -CLIC *)
  Suf(0, "l-i");  (* L-IC *)
  Suf(0, "h-i");  (* H-IC *)
  Suf(0, "f-i");  (* F-IC *)
  Suf(0, "d-i");  (* D-IC *)
  Suf(0, "-bi");  (* -BIC *)
  Suf(0, "a-i");  (* A-IC *)
  Suf(0, "-ma");  (* -MAC *)
  Suf(0, "i-a");  (* I-AC *)
  End;
  Begin("d");
  Suf(0, "-wor");  (* -WORD *)
  Suf(0, "-lor");  (* -LORD *)
  Suf(0, "-for");  (* -FORD *)
  Suf(0, "-yar");  (* -YARD *)
  Suf(0, "-war");  (* -WARD *)
  Suf(0, "-guar");  (* -GUARD *)
  Suf(0, "-tar");  (* -TARD *)
  Suf(0, "-boar");  (* -BOARD *)
  Suf(0, "-nar");  (* -NARD *)
  Suf(0, "-liar");  (* -LIARD *)
  Suf(0, "-iar");  (* -IARD *)
  Suf(0, "-gar");  (* -GARD *)
  Suf(0, "-bar");  (* -BARD *)
  Suf(0, "-ro");  (* -ROD *)
  Suf(0, "-woo");  (* -WOOD *)
  Suf(0, "-hoo");  (* -HOOD *)
  Suf(0, "-mon");  (* -MOND *)
  Suf(0, "-ten");  (* -TEND *)
  Suf(0, "-stan");  (* -STAND *)
  Suf(0, "-lan");  (* -LAND *)
  Suf(0, "-han");  (* -HAND *)
  Suf(0, "-hol");  (* -HOLD *)
  Suf(0, "-fol");  (* -FOLD *)
  Suf(0, "-fiel");  (* -FIELD *)
  Suf(0, "-vi");  (* -VID *)
  Suf(0, "-ci");  (* -CID *)
  Suf(0, "-sai");  (* -SAID *)
  Suf(0, "-mai");  (* -MAID *)
  Suf(0, "t-te");  (* T-TED *)
  Suf(0, "t-e");  (* T-ED *)
  Suf(0, "-dre");  (* -DRED *)
  Suf(0, "-cre");  (* -CRED *)
  Suf(0, "-bre");  (* -BRED *)
  Suf(0, "v-ele");  (* V-ELED *)
  Suf(NoMark, "al-e");  (* AL/ED *)
  Suf(NoMark+Stop, "-ee");  (* /EED *)
  Suf(Stop, "ed-de");  (* ED-DED *)
  Suf(0, "d-de");  (* D-DED *)
  Suf(Stop, "ed-e");  (* ED-ED *)
  Suf(0, "d-e");  (* D-ED *)
  Suf(0, "-duce");  (* -DUCED *)
  Suf(Before+NoMark, "e");  (* E/D *)
  Suf(0, "-stea");  (* -STEAD *)
  Suf(0, "-hea");  (* -HEAD *)
  End;
  Begin("e");
  Suf(0, "ar-iz");  (* AR-IZE *)
  Suf(0, "an-iz");  (* AN-IZE *)
  Suf(0, "al-iz");  (* AL-IZE *)
  Suf(0, "-ard-iz");  (* -ARD-IZE *)
  Suf(0, "-selv");  (* -SELVE *)
  Suf(0, "-kniv");  (* -KNIVE *)
  Suf(0, "-liev");  (* -LIEVE *)
  Suf(NoMark, "-qu");  (* /QUE *)
  Suf(0, "on-tin-u");  (* ON-TIN-UE *)
  Suf(0, "-nu");  (* -NUE *)
  Suf(0, "-du");  (* -DUE *)
  Suf(Before+NoMark, "u");  (* U/E *)
  Suf(Before+NoMark, "quat");  (* QUAT/E *)
  Suf(0, "u-at");  (* U-ATE *)
  Suf(0, "-stat");  (* -STATE *)
  Suf(0, "-tat");  (* -TATE *)
  Suf(0, "-tor-at");  (* -TOR-ATE *)
  Suf(0, "en-at");  (* EN-ATE *)
  Suf(0, "-mat");  (* -MATE *)
  Suf(0, "-hous");  (* -HOUSE *)
  Suf(0, "-clos");  (* -CLOSE *)
  Suf(0, "i-os");  (* I-OSE *)
  Suf(0, "-wis");  (* -WISE *)
  Suf(0, "as-ur");  (* AS-URE *)
  Suf(Stop, "-sur");  (* -SURE *)
  Suf(0, "-fig-ur");  (* -FIG-URE *)
  Suf(Stop, "-tr");  (* -TRE *)
  Suf(0, "-stor");  (* -STORE *)
  Suf(0, "-for");  (* -FORE *)
  Suf(0, "-wher");  (* -WHERE *)
  Suf(0, "-spher");  (* -SPHERE *)
  Suf(0, "-dr");  (* -DRE *)
  Suf(0, "-cr");  (* -CRE *)
  Suf(0, "-br");  (* -BRE *)
  Suf(0, "-scop");  (* -SCOPE *)
  Suf(0, "y-on");  (* Y-ONE *)
  Suf(0, "-ston");  (* -STONE *)
  Suf(0, "-phon");  (* -PHONE *)
  Suf(0, "-gon");  (* -GONE *)
  Suf(0, "e-on");  (* E-ONE *)
  Suf(Stop, "-enn");  (* -ENNE *)
  Suf(Stop, "a-rin");  (* A-RINE *)
  Suf(0, "-clin");  (* -CLINE *)
  Suf(0, "-lin");  (* -LINE *)
  Suf(0, "-rou-tin");  (* -ROU-TINE *)
  Suf(0, "-som");  (* -SOME *)
  Suf(0, "-com");  (* -COME *)
  Suf(0, "-tim");  (* -TIME *)
  Suf(0, "-zl");  (* -ZLE *)
  Suf(0, "-tl");  (* -TLE *)
  Suf(0, "-sl");  (* -SLE *)
  Suf(0, "-pl");  (* -PLE *)
  Suf(0, "-vill");  (* -VILLE *)
  Suf(0, "ck-l");  (* CK-LE *)
  Suf(0, "-kl");  (* -KLE *)
  Suf(0, "-gl");  (* -GLE *)
  Suf(0, "-fl");  (* -FLE *)
  Suf(0, "-dl");  (* -DLE *)
  Suf(0, "-cl");  (* -CLE *)
  Suf(0, "-pa-bl");  (* -PA-BLE *)
  Suf(0, "fa-bl");  (* FA-BLE *)
  Suf(0, "-ca-bl");  (* -CA-BLE *)
  Suf(0, "-stabl");  (* -STABLE *)
  Suf(0, "-abl");  (* -ABLE *)
  Suf(0, "-bl");  (* -BLE *)
  Suf(0, "-dal");  (* -DALE *)
  Suf(0, "-mal");  (* -MALE *)
  Suf(0, "-sal");  (* -SALE *)
  Suf(0, "-lik");  (* -LIKE *)
  Suf(Before+NoMark+Stop, "g-uag");  (* -G/UAGE *)
  Suf(0, "-riag");  (* -RIAGE *)
  Suf(0, "er-ag");  (* ER-AGE *)
  Suf(0, "m-ag");  (* M-AGE *)
  Suf(0, "k-ag");  (* K-AGE *)
  Suf(0, "d-ag");  (* D-AGE *)
  Suf(0, "-wif");  (* -WIFE *)
  Suf(0, "-knif");  (* -KNYFE *)
  Suf(0, "-se");  (* -SEE *)
  Suf(0, "-fre");  (* -FREE *)
  Suf(Before+NoMark+Stop, "e");  (* EE *)
  Suf(0, "-wid");  (* -WIDE *)
  Suf(0, "-tid");  (* -TIDE *)
  Suf(0, "-sid");  (* -SIDE *)
  Suf(0, "-quenc");  (* -QUENCE *)
  Suf(0, "-flu-enc");  (* -FLU-ENCE *)
  Suf(Stop, "es-enc");  (* ES-ENCE *)
  Suf(0, "er-enc");  (* ER-ENCE *)
  Suf(0, "i-enc");  (* I-ENCE *)
  Suf(Stop, "-sanc");  (* -SANCE *)
  Suf(0, "er-anc");  (* ER-ANCE *)
  Suf(0, "ar-anc");  (* AR-ANCE *)
  Suf(0, "-nanc");  (* -NANCE *)
  Suf(0, "-bal-anc");  (* -BAL-ANCE *)
  Suf(0, "i-anc");  (* I-ANCE *)
  Suf(0, "-jus-tic");  (* -JUS-TICE *)
  Suf(0, "-stic");  (* -STICE *)
  Suf(0, "-piec");  (* -PIECE *)
  Suf(0, "-plac");  (* -PLACE *)
  Suf(Before+NoMark+Stop, "");  (* /E *)
  End;
  Begin("f");
  Suf(0, "-of");  (* -OFF *)
  Suf(0, "-proo");  (* -PROOF *)
  Suf(0, "-sel");  (* -SELF *)
  Suf(0, "-ri");  (* -RIF *)
  Suf(Stop, "-lie");  (* -LIEF *)
  End;
  Begin("g");
  Suf(0, "-lo");  (* -LOG *)
  Suf(0, "-lon");  (* -LONG *)
  Suf(0, "t-tin");  (* T-TING *)
  Suf(0, "-strin");  (* -STRING *)
  Suf(0, "r-rin");  (* R-RING *)
  Suf(0, "p-pin");  (* P-PING *)
  Suf(0, "n-nin");  (* N-NING *)
  Suf(0, "m-min");  (* M-MING *)
  Suf(0, "l-lin");  (* L-LING *)
  Suf(0, "-zlin");  (* -ZLING *)
  Suf(0, "-tlin");  (* -TLING *)
  Suf(Stop, "s-lin");  (* S-LING *)
  Suf(0, "r-lin");  (* R-LING *)
  Suf(0, "-plin");  (* -PLING *)
  Suf(0, "n-klin");  (* N-KLING *)
  Suf(0, "k-lin");  (* K-LING *)
  Suf(0, "-glin");  (* -GLING *)
  Suf(0, "-flin");  (* -FLING *)
  Suf(0, "-dlin");  (* -DLING *)
  Suf(0, "-clin");  (* -CLING *)
  Suf(0, "-blin");  (* -BLING *)
  Suf(0, "y-thin");  (* Y-THING *)
  Suf(0, "eeth-in");  (* EETH-ING *)
  Suf(0, "e-thin");  (* E-THING *)
  Suf(0, "g-gin");  (* G-GING *)
  Suf(0, "d-din");  (* D-DING *)
  Suf(0, "b-bin");  (* B-BING *)
  Suf(0, "-in");  (* -ING *)
  End;
  Begin("h");
  Suf(0, "-mout");  (* -MOUTH *)
  Suf(0, "-wort");  (* -WORTH *)
  Suf(0, "-wit");  (* -WITH *)
  Suf(0, "t-tis");  (* T-TISH *)
  Suf(0, "e-tis");  (* E-TISH *)
  Suf(0, "p-pis");  (* P-PISH *)
  Suf(0, "r-nis");  (* R-NISH *)
  Suf(0, "n-nis");  (* N-NISH *)
  Suf(0, "-plis");  (* -PLISH *)
  Suf(0, "-guis");  (* -GUISH *)
  Suf(0, "-glis");  (* -GLISH *)
  Suf(0, "b-lis");  (* B-LISH *)
  Suf(0, "g-gis");  (* G-GISH *)
  Suf(0, "d-dis");  (* D-DISH *)
  Suf(0, "-is");  (* -ISH *)
  Suf(0, "-grap");  (* -GRAPH *)
  Suf(0, "-bor-oug");  (* -BOR-OUGH *)
  Suf(0, "-burg");  (* -BURGH *)
  Suf(0, "-vic");  (* -VICH *)
  Suf(0, "-na");  (* -NAH *)
  Suf(0, "-la");  (* -LAH *)
  Suf(0, "-mi-a");  (* -MI-AH *)
  End;
  Begin("i");
  Suf(0, "-tr");  (* -TRI *)
  Suf(0, "-ch");  (* -CHI *)
  Suf(Before, "if");  (* IF-I *)
  Suf(Before, "ed");  (* ED-I *)
  Suf(0, "-asci");  (* -ASCII *)
  Suf(0, "-sem");  (* -SEMI *)
  End;
  Begin("k");
  Suf(0, "-wor");  (* -WORK *)
  Suf(0, "-mar");  (* -MARK *)
  Suf(0, "-boo");  (* -BOOK *)
  Suf(0, "-wal");  (* -WALK *)
  Suf(0, "-crac");  (* -CRACK *)
  Suf(0, "-bac");  (* -BACK *)
  End;
  Begin("l");
  Suf(0, "-fu");  (* -FUL *)
  Suf(0, "s-wel");  (* S-WELL *)
  Suf(0, "-tel");  (* -TELL *)
  Suf(0, "-shel");  (* -SHELL *)
  Suf(0, "-stal");  (* -STALL *)
  Suf(0, "s-ta");  (* S-TAL *)
  Suf(0, "-bal");  (* -BALL *)
  Suf(0, "-cal");  (* -CALL *)
  Suf(0, "v-e");  (* V-EL *)
  Suf(0, "u-e");  (* U-EL *)
  Suf(0, "k-e");  (* K-EL *)
  Suf(0, "th-e");  (* TH-EL *)
  Suf(0, "tch-e");  (* TCH-EL *)
  Suf(0, "a-e");  (* A-EL *)
  Suf(NoMark+Stop, "-qua");  (* /QUAL *)
  Suf(Stop, "u-a");  (* U-AL *)
  Suf(0, "-ta");  (* -TAL *)
  Suf(0, "ur-a");  (* UR-AL *)
  Suf(Stop, "g-o-na");  (* G-O-NAL *)
  Suf(0, "on-a");  (* ON-AL *)
  Suf(0, "-na");  (* -NAL *)
  Suf(0, "-tia");  (* -TIAL *)
  Suf(0, "-sia");  (* -SIAL *)
  Suf(Stop, "-tri-a");  (* -TRI-AL *)
  Suf(0, "ri-a");  (* RI-AL *)
  Suf(0, "-ni-a");  (* -NI-AL *)
  Suf(0, "-di-a");  (* -DI-AL *)
  Suf(0, "-cia");  (* -CIAL *)
  Suf(0, "-ga");  (* -GAL *)
  Suf(0, "-mea");  (* -MEAL *)
  Suf(Stop, "-rea");  (* -REAL *)
  Suf(0, "c-ti-ca");  (* C-TI-CAL *)
  Suf(0, "-si-ca");  (* -SI-CAL *)
  Suf(0, "-i-ca");  (* -I-CAL *)
  Suf(0, "-ca");  (* -CAL *)
  Suf(0, "-ba");  (* -BAL *)
  Suf(0, "-no-mi-a");  (* -NO-MI-AL *)
  End;
  Begin("m");
  Suf(0, "-nu");  (* -NUM *)
  Suf(0, "o-ri-u");  (* O-RI-UM *)
  Suf(Stop, "i-u");  (* I-UM *)
  Suf(Stop, "e-u");  (* E-UM *)
  Suf(0, "iv-is");  (* IV-ISM *)
  Suf(0, "-tis");  (* -TISM *)
  Suf(0, "i-mis");  (* I-MISM *)
  Suf(0, "al-is");  (* AL-ISM *)
  Suf(Stop, "e-is");  (* E-ISM *)
  Suf(Stop, "a-is");  (* A-ISM *)
  Suf(0, "-roo");  (* -ROOM *)
  Suf(0, "-do");  (* -DOM *)
  Suf(0, "-ha");  (* -HAM *)
  Suf(0, "-a-rith");  (* -A-RITHM *)
  Suf(0, "-rith");  (* -RITHM *)
  End;
  Begin("n");
  Suf(0, "-know");  (* -KNOWN *)
  Suf(0, "-tow");  (* -TOWN *)
  Suf(0, "-dow");  (* -DOWN *)
  Suf(0, "-tur");  (* -TURN *)
  Suf(0, "-spoo");  (* -SPOON *)
  Suf(0, "-noo");  (* -NOON *)
  Suf(0, "-moo");  (* -MOON *)
  Suf(0, "al-i-za-tio");  (* AL-I-ZA-TION *)
  Suf(0, "-i-za-tio");  (* -I-ZA-TION *)
  Suf(0, "l-i-a-tio");  (* L-I-A-TION *)
  Suf(0, "-tio");  (* -TION *)
  Suf(Stop, "s-sio");  (* S-SION *)
  Suf(0, "-sio");  (* -SION *)
  Suf(0, "n-io");  (* N-ION *)
  Suf(0, "-gio");  (* -GION *)
  Suf(0, "-cio");  (* -CION *)
  Suf(0, "-co");  (* -CON *)
  Suf(0, "-colo");  (* -COLON *)
  Suf(0, "-to");  (* -TON *)
  Suf(0, "is-o");  (* IS-ON *)
  Suf(0, "-so");  (* -SON *)
  Suf(0, "-ri");  (* -RIN *)
  Suf(0, "-pi");  (* -PIN *)
  Suf(0, "-ni");  (* -NIN *)
  Suf(0, "-mi");  (* -MIN *)
  Suf(0, "-li");  (* -LIN *)
  Suf(0, "-ki");  (* -KIN *)
  Suf(0, "-stei");  (* -STEIN *)
  Suf(0, "-tai");  (* -TAIN *)
  Suf(0, "ght-e");  (* GHT-EN *)
  Suf(0, "-wom-e");  (* -WOM-EN *)
  Suf(0, "-me");  (* -MEN *)
  Suf(0, "o-ke");  (* O-KEN *)
  Suf(0, "k-e");  (* K-EN *)
  Suf(0, "-tee");  (* -TEEN *)
  Suf(0, "-see");  (* -SEEN *)
  Suf(Stop, "-sa");  (* -SAN *)
  Suf(0, "-wom-a");  (* -WOM-AN *)
  Suf(0, "-ma");  (* -MAN *)
  Suf(0, "-tia");  (* -TIAN *)
  Suf(0, "-sia");  (* -SIAN *)
  Suf(Stop, "e-ia");  (* E-IAN *)
  Suf(0, "-cia");  (* -CIAN *)
  Suf(Before+NoMark, "ia");  (* IA/N *)
  Suf(0, "-clea");  (* -CLEAN *)
  Suf(0, "-mea");  (* -MEAN *)
  Suf(Stop, "e-a");  (* E-AN *)
  End;
  Begin("o");
  Suf(0, "-mac-r");  (* -MAC-RO *)
  End;
  Begin("p");
  Suf(0, "-grou");  (* -GROUP *)
  Suf(0, "-u");  (* -UP *)
  Suf(0, "-shi");  (* -SHIP *)
  Suf(0, "-kee");  (* -KEEP *)
  End;
  Begin("r");
  Suf(0, "-zar");  (* -ZARR *)
  Suf(Before+NoMark, "r");  (* R/R *)
  Suf(0, "-to");  (* -TOR *)
  Suf(Stop, "-so");  (* -SOR *)
  Suf(Stop, "-ri-o");  (* -RI-OR *)
  Suf(0, "iz-e");  (* IZ-ER *)
  Suf(0, "-cov-e");  (* -COV-ER *)
  Suf(0, "-ove");  (* -OVER *)
  Suf(0, "-ev-e");  (* -EV-ER *)
  Suf(0, "-com-put-e");  (* -COM-PUT-ER *)
  Suf(Stop, "us-te");  (* US-TER *)
  Suf(0, "ost-e");  (* OST-ER *)
  Suf(Stop, "-ac-te");  (* -AC-TER *)
  Suf(0, "-writ-e");  (* -WRIT-ER *)
  Suf(Stop, "is-te");  (* IS-TER *)
  Suf(Stop, "es-te");  (* ES-TER *)
  Suf(Stop, "as-te");  (* AS-TER *)
  Suf(0, "-ste");  (* -STER *)
  Suf(0, "ar-te");  (* AR-TER *)
  Suf(0, "rt-e");  (* RT-ER *)
  Suf(Stop, "m-e-te");  (* M-E-TER *)
  Suf(0, "-wa-te");  (* -WA-TER *)
  Suf(0, "r-e");  (* R-ER *)
  Suf(0, "op-e");  (* OP-ER *)
  Suf(0, "-pa-pe");  (* -PA-PER *)
  Suf(0, "wn-e");  (* WN-ER *)
  Suf(Stop, "s-ne");  (* S-NER *)
  Suf(0, "on-e");  (* ON-ER *)
  Suf(0, "rm-e");  (* RM-ER *)
  Suf(0, "-me");  (* -MER *)
  Suf(0, "ll-e");  (* LL-ER *)
  Suf(0, "d-dle");  (* D-DLER *)
  Suf(0, "-ble");  (* -BLER *)
  Suf(0, "k-e");  (* K-ER *)
  Suf(0, "n-the");  (* N-THER *)
  Suf(0, "-fa-the");  (* -FA-THER *)
  Suf(0, "ei-the");  (* EI-THER *)
  Suf(0, "th-e");  (* TH-ER *)
  Suf(0, "sh-e");  (* SH-ER *)
  Suf(0, "-phe");  (* -PHER *)
  Suf(0, "ch-e");  (* CH-ER *)
  Suf(0, "dg-e");  (* DG-ER *)
  Suf(0, "rd-e");  (* RD-ER *)
  Suf(0, "ound-e");  (* OUND-ER *)
  Suf(0, "ld-e");  (* LD-ER *)
  Suf(0, "id-e");  (* ID-ER *)
  Suf(0, "-duc-e");  (* -DUC-ER *)
  Suf(0, "nc-e");  (* NC-ER *)
  Suf(NoMark, "-e");  (* /ER *)
  Suf(0, "-sa");  (* -SAR *)
  Suf(Stop, "ac-u-la");  (* AC-U-LAR *)
  Suf(Stop, "ec-u-la");  (* EC-U-LAR *)
  Suf(Stop, "ic-u-la");  (* IC-U-LAR *)
  Suf(Stop, "eg-u-la");  (* EG-U-LAR *)
  End;
  Begin("s");
  Suf(Stop, "u-ou");  (* U-OUS *)
  Suf(0, "-tiou");  (* -TIOUS *)
  Suf(0, "-giou");  (* -GIOUS *)
  Suf(0, "-ciou");  (* -CIOUS *)
  Suf(Stop, "i-ou");  (* I-OUS *)
  Suf(0, "-geou");  (* -GEOUS *)
  Suf(0, "-ceou");  (* -CEOUS *)
  Suf(0, "e-ou");  (* E-OUS *)
  Suf(NoMark+Stop, "-u");  (* /US *)
  Suf(0, "-nes");  (* -NESS *)
  Suf(0, "-les");  (* -LESS *)
  Suf(NoMark+Stop, "-s");  (* /SS *)
  Suf(Stop, "p-o-li");  (* P-O-LIS *)
  Suf(NoMark+Stop, "-i");  (* /IS *)
  Suf(NoMark, "-xe");  (* X/ES *)
  Suf(NoMark, "-se");  (* S/ES *)
  Suf(NoMark, "sh-e");  (* SH/ES *)
  Suf(NoMark, "ch-e");  (* CH/ES *)
  Suf(Before+NoMark, "");  (* /S *)
  End;
  Begin("t");
  Suf(0, "ion-is");  (* ION-IST *)
  Suf(0, "in-is");  (* IN-IST *)
  Suf(0, "al-is");  (* AL-IST *)
  Suf(0, "l-o-gis");  (* L-O-GIST *)
  Suf(0, "ht-es");  (* HT-EST *)
  Suf(0, "i-es");  (* I-EST *)
  Suf(0, "g-ges");  (* G-GEST *)
  Suf(0, "g-es");  (* G-EST *)
  Suf(0, "d-des");  (* D-DEST *)
  Suf(0, "d-es");  (* D-EST *)
  Suf(0, "-cas");  (* -CAST *)
  Suf(0, "-hear");  (* -HEART *)
  Suf(0, "-foo");  (* -FOOT *)
  Suf(0, "i-o");  (* I-OT *)
  Suf(0, "-fron");  (* -FRONT *)
  Suf(0, "-prin");  (* -PRINT *)
  Suf(0, "-men");  (* -MENT *)
  Suf(0, "-cien");  (* -CIENT *)
  Suf(0, "i-an");  (* I-ANT *)
  Suf(0, "-wrigh");  (* -WRIGHT *)
  Suf(0, "-brigh");  (* -BRIGHT *)
  Suf(0, "-fligh");  (* -FLIGHT *)
  Suf(0, "-weigh");  (* -WEIGHT *)
  Suf(0, "-shif");  (* -SHIFT *)
  Suf(0, "-craf");  (* -CRAFT *)
  Suf(Stop, "dg-e");  (* DG-ET *)
  Suf(0, "-goa");  (* -GOAT *)
  Suf(0, "-coa");  (* -COAT *)
  Suf(0, "-boa");  (* -BOAT *)
  Suf(0, "-wha");  (* -WHAT *)
  Suf(0, "-cui");  (* -CUIT *)
  End;
  Begin("y");
  Suf(Stop, "es-t");  (* ES-TY *)
  Suf(Stop, "qui-t");  (* QUI-TY *)
  Suf(0, "-ti-t");  (* -TI-TY *)
  Suf(Stop, "os-i-t");  (* OS-I-TY *)
  Suf(0, "-si-t");  (* -SI-TY *)
  Suf(0, "in-i-t");  (* IN-I-TY *)
  Suf(0, "ni-t");  (* NI-TY *)
  Suf(Stop, "fa-bil-i-t");  (* FA-BIL-I-TY *)
  Suf(0, "-ca-bil-i-t");  (* -CA-BIL-I-TY *)
  Suf(0, "-pa-bil-i-t");  (* -PA-BIL-I-TY *)
  Suf(0, "-bil-i-t");  (* -BIL-I-TY *)
  Suf(0, "i-t");  (* I-TY *)
  Suf(0, "-bur");  (* -BUR-Y *)
  Suf(0, "-to-r");  (* -TO-RY *)
  Suf(0, "-quar");  (* -QUAR-Y *)
  Suf(Stop, "u-ar");  (* U-ARY *)
  Suf(0, "-men-ta-r");  (* -MEN-TA-RY *)
  Suf(0, "ion-ar");  (* ION-ARY *)
  Suf(0, "i-ar");  (* I-ARY *)
  Suf(0, "n-o-m");  (* N-O-MY *)
  Suf(0, "-pl");  (* -PLY *)
  Suf(0, "g-gl");  (* G-GLY *)
  Suf(0, "-pa-bl");  (* -PA-BLY *)
  Suf(0, "fa-bl");  (* FA-BLY *)
  Suf(0, "-ca-bl");  (* -CA-BLY *)
  Suf(0, "-abl");  (* -ABLY *)
  Suf(0, "-bl");  (* -BLY *)
  Suf(0, "-l");  (* -LY *)
  Suf(0, "-sk");  (* -SKY *)
  Suf(Stop, "g-ra-ph");  (* G-RA-PHY *)
  Suf(0, "l-o-g");  (* L-O-GY *)
  Suf(0, "-f");  (* -FY *)
  Suf(0, "-ne");  (* -NEY *)
  Suf(0, "-le");  (* -LEY *)
  Suf(0, "ck-e");  (* CK-EY *)
  Suf(0, "-ke");  (* -KEY *)
  Suf(0, "-bod");  (* -BODY *)
  Suf(0, "-stud");  (* -STUDY *)
  Suf(Before+NoMark+Stop, "eed");  (* EEDY *)
  Suf(0, "-b");  (* -BY *)
  Suf(0, "-wa");  (* -WAY *)
  Suf(0, "-da");  (* -DAY *)
  End

END Tables;

BEGIN
  thresh := Thresh; hbuf := NIL; nexth := 0; hyend := 0; hyp := 0;
  Tables
END TroffHyph.
