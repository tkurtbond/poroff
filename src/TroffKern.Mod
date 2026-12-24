MODULE TroffKern;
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
 * Copyright 1989 Sun Microsystems, Inc.  All rights reserved.
 * Copyright 2003 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "t6.c	1.9	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)t6.c	1.194 (gritter) 2/7/10
 *)
(*
 * Changes Copyright (c) 2014, 2015 Carsten Kunze <carsten.kunze at arcor.de>
 *)
(*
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
(* TroffKern: the requests of kerning, tracking and OpenType features.
   From t6.c: casekern, casefkern, casekernpair, kernsingle,
   casekernafter, casekernbefore, tracknum, casetrack, getfeature and
   casefeature; n1.c: errprint's %C. CDDL, as they are. The tables they
   fill are TroffFonts' (.kernpair's pairs, each position's kernafter,
   kernbefore, track and ftr), read by TroffWidth's getcw and getkw.
   And caselhang and caserhang, kernsingle's too, whose tables
   TroffLine's setlhang and setrhang read. *)

IMPORT RoffDiag, RoffAfm, RoffStrings, C := TroffChars, I := TroffInput,
  Msg := TroffMsg, N := TroffNum, E := TroffEnv, F := TroffFonts,
  W := TroffWidth, T := TroffMain, Fr := TroffFontReqs, FT := TroffFontTab;

CONST
  Space = 20H;
  NC = 1024;  (* getfeature's name holds NC - 2 characters *)
  (* kernsingle's tables *)
  KernAfter = 0; KernBefore = 1; Lhang = 2; Rhang = 3;

TYPE
  Tchars = POINTER TO ARRAY OF C.Tchar;

VAR
  savfont, savfont1: INTEGER;  (* the fonts before a request set f's *)

(* The current font set to f while a request reads f's characters, so
   that a name is looked for there, and set back after *)
PROCEDURE SetFont(f: INTEGER);
BEGIN
  savfont := E.env.font; savfont1 := E.env.font1;
  E.env.font := f; E.env.font1 := f;
  W.Mchbits
END SetFont;

PROCEDURE RestoreFont;
BEGIN
  E.env.font := savfont; E.env.font1 := savfont1;
  W.Mchbits
END RestoreFont;

(* macname: the name rq *)
PROCEDURE PutName(rq: INTEGER);
VAR s: RoffStrings.String;
BEGIN
  s := F.Name(rq); RoffDiag.String(s^)
END PutName;

(* a font's name in .feature's messages: its FontName, as in the C *)
PROCEDURE FontName(a: RoffAfm.Font);
BEGIN
  IF a.fontname # NIL THEN RoffDiag.String(a.fontname^)
  ELSE RoffDiag.String("(null)")
  END
END FontName;

(* errprint's %C: c as it was written, as far as can be told: itself
   below 128, \(xx for a device's name (its first two characters), else
   its Unicode code as U+XXXX, or nothing if it has none *)
PROCEDURE PutChar(c: C.Tchar);
VAR i, k, d: INTEGER; name: RoffStrings.String; hex: ARRAY 8 OF CHAR;
BEGIN
  i := C.Cbits(c);
  IF i < 128 THEN RoffDiag.Char(CHR(i))
  ELSIF i < 128 + FT.nchtab THEN
    (* the empty name past the device's is its first's, in makedev *)
    IF i - 128 < F.dev.nnames THEN name := F.dev.names[i - 128]
    ELSE name := F.dev.names[0]
    END;
    RoffDiag.String("\(");
    RoffDiag.Char(name[0]);
    IF LEN(name^) > 1 THEN RoffDiag.Char(name[1]) END
  ELSE
    i := F.Tr2un(i, C.Fbits(c));
    IF i # -1 THEN
      k := 0;
      REPEAT
        d := i MOD 16;
        IF d < 10 THEN hex[k] := CHR(ORD("0") + d)
        ELSE hex[k] := CHR(ORD("A") + d - 10)
        END;
        INC(k); i := i DIV 16
      UNTIL i = 0;
      WHILE k < 4 DO hex[k] := "0"; INC(k) END;
      RoffDiag.String("U+");
      WHILE k > 0 DO DEC(k); RoffDiag.Char(hex[k]) END
    END
  END
END PutChar;

(* The characters of a request's argument, on the font f (named rq),
   to the next space or the line's end, in cp, a of them; and UNPAD
   (\ ) among them if unpad. A character found on another font (a
   special one) is left out, with a warning. *)
PROCEDURE Chars(f, rq: INTEGER; unpad: BOOLEAN; VAR cp: Tchars;
  VAR a: INTEGER);
VAR c: C.Tchar; j, k: INTEGER; t: Tchars;
BEGIN
  a := 0;
  LOOP
    c := I.Getch(); j := C.Cbits(c);
    IF ~((j > Space) OR unpad & (j = C.Unpad)) THEN EXIT END;
    IF C.Fbits(c) # f THEN
      IF Msg.Warns(Msg.WarnChar) THEN
        Msg.Begin; RoffDiag.String("glyph "); PutChar(c);
        RoffDiag.String(" not in font "); PutName(rq);
        Msg.End
      END
    ELSE
      IF cp = NIL THEN NEW(cp, 16)
      ELSIF a = LEN(cp^) THEN
        NEW(t, 2 * a);
        FOR k := 0 TO a - 1 DO t[k] := cp[k] END;
        cp := t
      END;
      cp[a] := c; INC(a)
    END
  END
END Chars;

(* casekern: .kern N, pairs kerned unless N is 0 *)
PROCEDURE CaseKern;
BEGIN
  IF I.Skip(FALSE) OR (N.Hatoi() # 0) THEN W.kern := 1 ELSE W.kern := 0 END
END CaseKern;

(* casefkern: .fkern F N, F's AFM kerning less than N none, and none
   at all if N is 0; with no N, all of it *)
PROCEDURE CaseFkern;
VAR f, j: INTEGER;
BEGIN
  INC(I.lgf);
  IF I.Skip(TRUE) THEN RETURN END;
  f := F.FindFt(I.Getrq({1}), TRUE);
  IF f < 0 THEN RETURN END;
  IF I.Skip(FALSE) THEN F.pos[f].kernfont := 0
  ELSE
    j := N.Hatoi();
    IF ~N.nonumb THEN
      IF j # 0 THEN F.pos[f].kernfont := j ELSE F.pos[f].kernfont := -1 END
    END
  END
END CaseFkern;

(* casekernpair: .kernpair F cs G ds N, each character of cs on F then
   each of ds on G kerned by N thousandths of an em, in place of their
   AFM font's kerning. An argument missing does nothing. *)
PROCEDURE CaseKernpair;
VAR f, g, rq, a, b, n, i, j, c, e: INTEGER; cp, dp: Tchars;
BEGIN
  INC(I.lgf);
  IF I.Skip(TRUE) THEN RETURN END;
  rq := I.Getrq({1});
  f := F.FindFt(rq, TRUE);
  IF f < 0 THEN RETURN END;
  SetFont(f);
  cp := NIL; dp := NIL; a := 0; b := 0;
  IF ~I.Skip(TRUE) THEN Chars(f, rq, TRUE, cp, a) END;
  IF (a # 0) & ~I.Skip(TRUE) THEN
    rq := I.Getrq({1});
    g := F.FindFt(rq, TRUE);
    IF g >= 0 THEN
      E.env.font := g; E.env.font1 := g; W.Mchbits;
      IF ~I.Skip(TRUE) THEN Chars(g, rq, TRUE, dp, b) END;
      IF (b # 0) & ~I.Skip(TRUE) THEN
        INC(N.noscale); n := N.Hatoi(); DEC(N.noscale);
        n := Fr.Unitconv(n);
        FOR i := 0 TO a - 1 DO
          c := C.Cbits(cp[i]);
          IF c # 0 THEN
            IF c = C.Unpad THEN c := Space END;
            FOR j := 0 TO b - 1 DO
              e := C.Cbits(dp[j]);
              IF e # 0 THEN
                IF e = C.Unpad THEN e := Space END;
                F.Kadd(c, f, e, g, n)
              END
            END
          END
        END
      END
    END
  END;
  RestoreFont
END CaseKernpair;

(* kernsingle: .kernafter F cs N ds M ..., each character of cs on F
   kerned by N thousandths of an em after it, each of ds by M, and so
   on, into the table of f that get gives (TroffFonts' kernafter,
   kernbefore, lhang or rhang) *)
PROCEDURE KernSingle(which: INTEGER);
VAR f, rq, a, n, j: INTEGER; twice: BOOLEAN; cp: Tchars; p: F.Pos;
BEGIN
  INC(I.lgf);
  IF I.Skip(TRUE) THEN RETURN END;
  rq := I.Getrq({1});
  f := F.FindFt(rq, TRUE);
  IF f < 0 THEN RETURN END;
  SetFont(f);
  p := F.pos[f]; cp := NIL; twice := FALSE;
  WHILE ~I.Skip(~twice) DO
    twice := TRUE;
    Chars(f, rq, FALSE, cp, a);
    IF I.Skip(TRUE) THEN RestoreFont; RETURN END;
    INC(N.noscale); n := N.Hatoi(); DEC(N.noscale);
    n := Fr.Unitconv(n);
    FOR j := 0 TO a - 1 DO
      CASE which OF
        KernAfter: F.SetSingle(p.kernafter, C.Cbits(cp[j]), n)
      | KernBefore: F.SetSingle(p.kernbefore, C.Cbits(cp[j]), n)
      | Lhang: F.SetSingle(p.lhang, C.Cbits(cp[j]), n)
      | Rhang: F.SetSingle(p.rhang, C.Cbits(cp[j]), n)
      END
    END
  END;
  RestoreFont
END KernSingle;

PROCEDURE CaseKernafter; BEGIN KernSingle(KernAfter) END CaseKernafter;
PROCEDURE CaseKernbefore; BEGIN KernSingle(KernBefore) END CaseKernbefore;
PROCEDURE CaseLhang; BEGIN KernSingle(Lhang) END CaseLhang;
PROCEDURE CaseRhang; BEGIN KernSingle(Rhang) END CaseRhang;

(* tracknum: a number of .track's, in points if it has no unit *)
PROCEDURE TrackNum(): INTEGER;
BEGIN
  IF I.Skip(TRUE) THEN END;
  N.dfact := N.inch; N.dfactd := 72; N.res := N.vert;
  RETURN N.Inumb0()
END TrackNum;

(* casetrack: .track F s1 n1 s2 n2, F's characters n1 points apart at
   the size s1 and less, n2 at s2 and more, and in between in
   proportion; all four, or nothing is set *)
PROCEDURE CaseTrack;
VAR j, s1, n1, s2, n2: INTEGER;
BEGIN
  IF I.Skip(TRUE) THEN RETURN END;
  j := F.FindFt(I.Getrq({1}), TRUE);
  IF j < 0 THEN RETURN END;
  s1 := TrackNum();
  IF ~N.nonumb THEN
    n1 := TrackNum();
    IF ~N.nonumb THEN
      s2 := TrackNum();
      IF ~N.nonumb THEN
        n2 := TrackNum();
        IF ~N.nonumb THEN
          F.pos[j].track.s1 := s1; F.pos[j].track.n1 := n1;
          F.pos[j].track.s2 := s2; F.pos[j].track.n2 := n2;
          W.ZapWCache(FALSE)
        END
      END
    END
  END
END CaseTrack;

(* getfeature: one feature of .feature's, a's tag, applied to f's
   characters (its substitutions put in f's .ftr table), or with a -
   before it, undone; FALSE at the line's end. The C leaves the last
   character of a name of NC - 2 or more unset (decision 11): here the
   name is the NC - 2 read. *)
PROCEDURE GetFeature(a: RoffAfm.Font; f: INTEGER): BOOLEAN;
VAR name: ARRAY NC OF CHAR; c, i, j, ch1, ch2: INTEGER; minus: BOOLEAN;
  fp: RoffAfm.Feature; t: F.Ints;
BEGIN
  IF I.Skip(FALSE) THEN RETURN FALSE END;
  c := I.Getach();
  minus := FALSE;
  IF c = ORD("-") THEN c := I.Getach(); minus := TRUE
  ELSIF c = ORD("+") THEN c := I.Getach()
  ELSIF c = 0 THEN RETURN FALSE
  END;
  i := 0;
  LOOP
    name[i] := CHR(c); INC(i);
    c := I.Getach();
    IF (c = 0) OR (i = NC - 2) THEN EXIT END
  END;
  name[i] := 0X;
  fp := a.features;
  WHILE (fp # NIL) & (fp.name^ # name) DO fp := fp.next END;
  IF fp # NIL THEN
    t := F.pos[f].ftr;
    FOR j := 0 TO fp.npairs - 1 DO
      ch1 := fp.pairs[j].ch1; ch2 := fp.pairs[j].ch2;
      IF (ch1 >= 0) & (ch1 < LEN(t^)) THEN
        IF ~minus THEN t[ch1] := ch2
        ELSIF t[ch1] = ch2 THEN t[ch1] := ch1
        END
      END
    END
  ELSE
    Msg.Begin; RoffDiag.String("no feature named "); RoffDiag.String(name);
    RoffDiag.String(" in font "); FontName(a); Msg.End
  END;
  RETURN TRUE
END GetFeature;

(* casefeature: .feature F tag -tag ..., the OpenType font F's
   features (its single substitutions) applied, or undone *)
PROCEDURE CaseFeature;
VAR rq, f: INTEGER; a: RoffAfm.Font;
BEGIN
  INC(I.lgf);
  IF I.Skip(TRUE) THEN RETURN END;
  rq := I.Getrq({1});
  f := F.FindFt(rq, TRUE);
  IF f < 0 THEN RETURN END;
  a := F.pos[f].afm;
  IF (F.pos[f].afmpos <= 0) OR (a.type # RoffAfm.Otf) & (a.type # RoffAfm.Ttf) THEN
    Msg.Begin; RoffDiag.String("font "); PutName(rq);
    RoffDiag.String(" is not an OpenType font"); Msg.End
  ELSIF a.features = NIL THEN
    Msg.Begin; RoffDiag.String("font "); FontName(a);
    RoffDiag.String(" has no OpenType features"); Msg.End
  ELSE
    WHILE GetFeature(a, f) DO END
  END
END CaseFeature;

PROCEDURE Init*;
BEGIN
  T.Set("kern", CaseKern); T.Set("fkern", CaseFkern);
  T.Set("kernpair", CaseKernpair); T.Set("kernafter", CaseKernafter);
  T.Set("kernbefore", CaseKernbefore); T.Set("track", CaseTrack);
  T.Set("feature", CaseFeature); T.Set("lhang", CaseLhang);
  T.Set("rhang", CaseRhang)
END Init;

END TroffKern.
