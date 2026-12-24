MODULE TroffGlyphs;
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
(*	from OpenSolaris "t6.c	1.9	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)t6.c	1.194 (gritter) 2/7/10
 *)
(*
 * Changes Copyright (c) 2014 Carsten Kunze <carsten.kunze at arcor.de>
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
(* TroffGlyphs: characters by name and by number, and characters above
   7FH, found on the fonts mounted. From t6.c: setch (\(, \[, \C),
   setabs (\N), postchar1, postchar, ufmap, un2tr, setuc0,
   casefallback and casehidechar; n1.c: setuc's search of the device's
   names, for \U'27' and \U'60'. CDDL, as they are.

   A name is looked for on the current font (by its AFM name), then on
   the fonts .fallback names for it, then on the fonts from the special
   font on; a Unicode code on the fonts' Unicode tables first, and then
   by the names Unicode gives it, and last among .char's characters
   (TroffCharTab). A fallback .fchar is not taken from a fallback font
   or a special one. html is never set. *)

IMPORT S := RoffStrings, RoffDiag, RoffAfm, RoffUnimap,
  C := TroffChars, I := TroffInput, Msg := TroffMsg, N := TroffNum,
  E := TroffEnv, Es := TroffEscapes, F := TroffFonts, W := TroffWidth,
  T := TroffMain, Cp := TroffCopy, CT := TroffCharTab, FT := TroffFontTab;

CONST
  NC = 1024;  (* setch's buffer: NC *)
  Nl = 0AH;
  Space = 20H;

TYPE
  Tchar = C.Tchar;

(* c with the environment's chbits but their font, and the font f:
   c |= chbits & ~FMASK; setfbits(c, f) *)
PROCEDURE OnFont(c: Tchar; f: INTEGER): Tchar;
BEGIN
  RETURN C.SetFbits(C.Word(C.Bits(c) + C.Bits(C.SetFbits(E.env.chbits, 0))),
    f)
END OnFont;

(* c with the environment's chbits: c | chbits *)
PROCEDURE WithBits(c: INTEGER): Tchar;
BEGIN
  RETURN C.Word(C.Bits(c) + C.Bits(E.env.chbits))
END WithBits;

(* postchar1: the character the AFM font at f has by the PostScript
   name, or 0. Its code is its place in fitab past the device's names,
   as an ASCII character's (fival[0]) or as its own (fival[1]). *)
PROCEDURE PostChar1(name-: ARRAY OF CHAR; f: INTEGER): INTEGER;
VAR np: RoffAfm.Name; p: F.Pos;
BEGIN
  p := F.pos[f];
  IF (p.afmpos > 0) & (p.afm # NIL) THEN
    (* the C's afmnamelook enters a name it hasn't, with no afpos; an
       entry not made is the same here *)
    np := RoffAfm.Find(p.afm, name);
    IF (np # NIL) & (np.afpos # 0) THEN
      IF (np.fival[0] # RoffAfm.NoCode) & (F.Fitab(f, np.fival[0]) # 0) THEN
        RETURN np.fival[0] + 32 + FT.nchtab + 128
      ELSIF (np.fival[1] # RoffAfm.NoCode)
          & (F.Fitab(f, np.fival[1]) # 0) THEN
        RETURN np.fival[1] + 32 + FT.nchtab + 128
      END
    END
  END;
  RETURN 0
END PostChar1;

(* postchar: the character called name, on the current font, its
   fallbacks or the fonts from the special font on, and its font in f;
   or 0 *)
PROCEDURE PostChar(name-: ARRAY OF CHAR; VAR f: INTEGER): INTEGER;
VAR c, i, j: INTEGER; fb: F.Ints;
BEGIN
  f := E.env.font;
  c := PostChar1(name, f);
  IF c # 0 THEN RETURN c END;
  fb := F.pos[f].fallback;
  IF fb # NIL THEN
    j := 0;
    WHILE (j < LEN(fb^)) & (fb[j] # 0) DO
      i := F.FindFt(fb[j], FALSE);
      IF i >= 0 THEN
        c := PostChar1(name, i);
        IF (c # 0) & ~CT.Fallback(c) THEN f := i; RETURN c END
      END;
      INC(j)
    END
  END;
  IF FT.smnt # 0 THEN
    i := FT.smnt;
    FOR j := 0 TO FT.nfonts - 1 DO
      IF F.pos[i].mounted THEN
        c := PostChar1(name, i);
        IF (c # 0) & ~CT.Fallback(c) THEN f := i; RETURN c END
      END;
      i := i MOD FT.nfonts + 1
    END
  END;
  RETURN 0
END PostChar;

(* Characters by name *)

PROCEDURE ^SetUc0(u: INTEGER): Tchar;

(* setch: \(xx, \[name] (k "[") and \C'name' (k "C"): the character, or
   0 for none, which is a space unless tryglf *)
PROCEDURE SetCh(k: INTEGER): Tchar;
VAR name: ARRAY NC + 1 OF CHAR; e: ARRAY 2 OF CHAR; c, j, f, l: INTEGER;
  t: Tchar; n: LONGINT; coded: BOOLEAN;

  PROCEDURE IsDigit(ch: CHAR): BOOLEAN;
  BEGIN
    RETURN (ch >= "0") & (ch <= "9")
  END IsDigit;

  PROCEDURE IsHex(ch: CHAR): BOOLEAN;
  BEGIN
    RETURN IsDigit(ch) OR (ch >= "a") & (ch <= "f") OR (ch >= "A") & (ch <= "F")
  END IsHex;

  (* s[from] up to s[to - 1] are hex digits *)
  PROCEDURE AllHex(s: ARRAY OF CHAR; from, to: INTEGER): BOOLEAN;
  BEGIN
    WHILE (from < to) & IsHex(s[from]) DO INC(from) END;
    RETURN from = to
  END AllHex;

BEGIN
  l := 0; e[0] := 0X; e[1] := 0X;
  IF k = ORD("C") THEN e[0] := CHR(I.Getach()) END;
  LOOP
    c := I.Getach();
    IF (c = 0) & (l < 2) THEN RETURN 0 END;
    IF l >= NC THEN name[l - 1] := 0X; EXIT END;
    IF (k = ORD("[")) & (c = ORD("]")) OR (k = ORD("C")) & (c = ORD(e[0]))
    THEN
      name[l] := 0X; EXIT
    END;
    name[l] := CHR(c); INC(l);
    IF (k = ORD("(")) & (l = 2) THEN name[l] := 0X; EXIT END;
    IF c = 0 THEN EXIT END
  END;
  (* amap: groff's names for the quotes *)
  IF name = "lq" THEN name := "``" ELSIF name = "rq" THEN name := "''" END;
  IF (k = ORD("[")) & (c # ORD("]")) THEN I.NoDelim(ORD("]")); RETURN Space END;
  IF (k = ORD("C")) & (c # ORD(e[0])) THEN I.NoDelim(ORD(e[0])); RETURN Space END;
  t := 0; coded := FALSE;
  IF (k = ORD("[")) OR (k = ORD("C")) THEN
    (* \[uXXXX] and \[charNNN]: the C reads them only under gemu, with
       four hex digits, and \[charNNN] only to 127 (in troff); any
       other way they are names no font has, and nothing is set. Here
       they are read always, with four to six hex digits, and
       \[charNNN] to 255 is the Latin-1 character, as groff does: the
       user's choice #2b (PLAN.md, Phase 9.1, chunk 5). *)
    l := SHORT(S.Length(name));
    IF (l >= 5) & (l <= 7) & (name[0] = "u") & AllHex(name, 1, l) THEN
      n := 0;
      FOR j := 1 TO l - 1 DO
        IF name[j] <= "9" THEN n := n * 16 + ORD(name[j]) - ORD("0")
        ELSE n := n * 16 + ORD(CAP(name[j])) - ORD("A") + 10
        END
      END;
      IF (n # 0) & (n <= 10FFFFH) THEN
        (* past four digits the C reads only the name, as a glyph's
           (sup.ttf's u1D400): that first, then the code *)
        IF l > 5 THEN
          c := PostChar(name, f);
          IF c # 0 THEN t := OnFont(c, f) END
        END;
        IF t = 0 THEN t := SetUc0(SHORT(n)); coded := TRUE END
      END
    ELSIF ((l = 6) OR (l = 7) & IsDigit(name[6])) & IsDigit(name[5])
        & IsDigit(name[4]) & (name[0] = "c") & (name[1] = "h")
        & (name[2] = "a") & (name[3] = "r") THEN
      n := 0;
      FOR j := 4 TO l - 1 DO n := n * 10 + ORD(name[j]) - ORD("0") END;
      IF n <= 127 THEN t := SHORT(n) + FT.nchtab + 128
      ELSIF n <= 255 THEN t := SetUc0(SHORT(n)); coded := TRUE
      END
    END;
    IF t = 0 THEN
      c := PostChar(name, f);
      IF c # 0 THEN t := OnFont(c, f) END
    END
  END;
  IF t = 0 THEN
    c := F.FindCh(name);
    IF c # 0 THEN t := WithBits(c) END
  END;
  IF (t = 0) & (k = ORD("(")) THEN
    c := PostChar(name, f);
    IF c # 0 THEN t := OnFont(c, f) END
  END;
  IF t = 0 THEN
    (* a .char of a name no font has *)
    c := F.PsCode(name, FALSE);
    IF c # 0 THEN
      c := c + FT.nchtab + 128 + 32 + 128 - 32 + FT.nchtab;
      IF CT.Text(c) # NIL THEN t := c END
    END
  END;
  (* once for each name (the user's #4a, PLAN.md, Phase 17.12); a code
     Un2tr has looked for has been warned of there *)
  IF (t = 0) & ~coded & Msg.Warns(Msg.WarnChar) & Msg.Once(name) THEN
    Msg.Begin; RoffDiag.String("missing glyph \"); RoffDiag.Char(CHR(k));
    RoffDiag.String(e); RoffDiag.String(name); RoffDiag.String(e);
    IF k = ORD("[") THEN RoffDiag.Char("]") END;
    Msg.End
  END;
  IF (t = 0) & (Cp.tryglf = 0) THEN t := Space END;
  RETURN t
END SetCh;

(* setabs: \N'n', the character with code n on the font, or 0 *)
PROCEDURE SetAbs(): Tchar;
VAR n: INTEGER; t: Tchar;
BEGIN
  t := I.Getch();
  n := N.Inumb(0);
  t := I.Getch();
  IF N.nonumb OR (n + FT.nchtab + 128 >= FT.nchars) THEN RETURN 0 END;
  (* The C checks only the top, so a negative n is the device's names
     from the end and then other characters and motions (\N'-300' put
     out V-8376607). An error and nothing set, as groff does: the
     user's choice #3b (PLAN.md, Phase 7.7, chunk 1). *)
  IF n < 0 THEN
    Msg.Begin; RoffDiag.String("negative character code in \N: ");
    RoffDiag.Int(n); Msg.End;
    RETURN 0
  END;
  RETURN n + FT.nchtab + 128
END SetAbs;

(* setuc's search of the device's names: \U'27' and \U'60' *)
PROCEDURE Special(name: ARRAY OF CHAR): Tchar;
VAR c: INTEGER;
BEGIN
  c := F.FindCh(name);
  IF c # 0 THEN RETURN WithBits(c) END;
  RETURN 0
END Special;

(* Characters by Unicode code *)

(* ufmap: the character the font at f has for the Unicode code u, its
   font in fp; or 0 *)
PROCEDURE UfMap(u, f: INTEGER; VAR fp: INTEGER): INTEGER;
VAR p: F.Pos; uc: RoffAfm.UniChar;
BEGIN
  p := F.pos[f];
  IF (u >= 0) & (u <= 0FFFFH) & (p.afmpos > 0) & (p.afm # NIL) THEN
    uc := RoffAfm.UniChars(p.afm, u);
    IF uc # NIL THEN fp := f; RETURN uc.code END
  END;
  RETURN 0
END UfMap;

(* un2tr: the troff character for the Unicode code u, and its font in
   fp; 0 if there is none, or a space without tryglf. A few codes are
   troff's own characters or motions. *)
PROCEDURE Un2tr(u: INTEGER; VAR fp: INTEGER): Tchar;
VAR i, j, k, c: INTEGER; t: Tchar; fb: F.Ints;
  ignored: BOOLEAN; buf, hex: ARRAY 12 OF CHAR;

  (* The character one of names is, as un2tr looks for it: each name
     on the current font, then each where postchar looks, then each
     that .char defines; 0 if none is *)
  PROCEDURE ByNames(um: RoffUnimap.Name; VAR fp: INTEGER): Tchar;
  VAR up: RoffUnimap.Name; j: INTEGER;
  BEGIN
    IF um = NIL THEN RETURN 0 END;
    up := um;
    REPEAT
      j := PostChar1(up.name^, E.env.font);
      IF j # 0 THEN fp := E.env.font; RETURN j END;
      up := up.next
    UNTIL up = NIL;
    up := um;
    REPEAT
      j := PostChar(up.name^, fp);
      IF j # 0 THEN RETURN j END;
      up := up.next
    UNTIL up = NIL;
    up := um;
    REPEAT
      j := F.PsCode(up.name^, FALSE);
      IF j # 0 THEN
        j := j + FT.nchtab + 128 + 32 + 128 - 32 + FT.nchtab;
        IF CT.Text(j) # NIL THEN RETURN j END
      END;
      up := up.next
    UNTIL up = NIL;
    RETURN 0
  END ByNames;

  (* u in four or more upper-case hex digits *)
  PROCEDURE UniHex(VAR s: ARRAY OF CHAR);
  VAR d: ARRAY 8 OF CHAR; x, k, m: INTEGER;
  BEGIN
    x := u; k := 0;
    REPEAT
      m := x MOD 16;
      IF m < 10 THEN d[k] := CHR(ORD("0") + m) ELSE d[k] := CHR(ORD("A") + m - 10) END;
      INC(k); x := x DIV 16
    UNTIL x = 0;
    WHILE k < 4 DO d[k] := "0"; INC(k) END;
    m := 0;
    WHILE k > 0 DO DEC(k); s[m] := d[k]; INC(m) END;
    s[m] := 0X
  END UniHex;

  (* "[uniXXXX]" *)
  PROCEDURE UniName(VAR s: ARRAY OF CHAR);
  VAR d: ARRAY 8 OF CHAR; m, k: INTEGER;
  BEGIN
    UniHex(d);
    s[0] := "["; s[1] := "u"; s[2] := "n"; s[3] := "i"; m := 4; k := 0;
    WHILE d[k] # 0X DO s[m] := d[k]; INC(m); INC(k) END;
    s[m] := "]"; s[m + 1] := 0X
  END UniName;

BEGIN
  CASE u OF
  | 0A0H: fp := E.env.font; RETURN C.Unpad
  | 0ADH: fp := E.env.font; RETURN E.env.ohc
  | 2002H: RETURN Es.Makem(N.em() DIV 2)
  | 2003H: RETURN Es.Makem(N.em())
  | 2004H: RETURN Es.Makem(N.em() DIV 3)
  | 2005H: RETURN Es.Makem(N.em() DIV 4)
  | 2006H, 2009H: RETURN Es.Makem(N.em() DIV 6)
  | 2007H: RETURN Es.Makem(W.Width(WithBits(ORD("0"))))
  | 2008H: RETURN Es.Makem(W.Width(WithBits(ORD("."))))
  | 200AH: RETURN Es.Makem(N.em() DIV 12)
  | 2010H: fp := E.env.font; RETURN ORD("-")
  | 2027H: fp := E.env.font; RETURN C.With(C.Ohc, C.BlBit)
  | 2060H: fp := E.env.font; RETURN C.Filler
  ELSE
    i := UfMap(u, E.env.font, fp);
    IF i # 0 THEN RETURN i END;
    (* by the names Unicode gives u, on the current font, then where
       postchar looks; after the C's table's names, the Adobe Glyph
       List's, and then uniXXXX and uXXXX, which the list gives any
       code (the user's #1a and #2a, PLAN.md, Phase 17.1), so that a
       glyph the table doesn't name is found (adotbelow, U+1EA1, in
       TeX Gyre's AFMs). ASCII is troff's own, below. *)
    t := ByNames(RoffUnimap.Names(u), fp);
    IF t # 0 THEN RETURN t END;
    IF u >= 80H THEN
      t := ByNames(RoffUnimap.More(u), fp);
      IF t # 0 THEN RETURN t END;
      t := ByNames(RoffUnimap.Forms(u), fp);
      IF t # 0 THEN RETURN t END
    END;
    fb := F.pos[E.env.font].fallback;
    IF fb # NIL THEN
      j := 0;
      WHILE (j < LEN(fb^)) & (fb[j] # 0) DO
        i := F.FindFt(fb[j], FALSE);
        IF i >= 0 THEN
          i := UfMap(u, i, fp);
          IF i # 0 THEN RETURN i END
        END;
        INC(j)
      END
    END;
    (* The C reuses i, the font, for ufmap's result: after a font that
       hasn't u, i is 0 and the next is 0 MOD nfonts + 1, so the
       search goes from smnt to 1, and to 1 again each time after,
       and never reaches the other positions. Only a code that a
       font's Unicode table has but no glyph name gives (OpenType's)
       comes this far: postchar, above, searches every position for
       the names. Every position is searched here, as groff searches
       every special font: the user's choice #2b (PLAN.md, Phase 7.7,
       chunk 1). *)
    IF FT.smnt # 0 THEN
      i := FT.smnt;
      FOR j := 0 TO FT.nfonts - 1 DO
        IF F.pos[i].mounted THEN
          k := UfMap(u, i, fp);
          IF k # 0 THEN RETURN k END
        END;
        i := i MOD FT.nfonts + 1
      END
    END;
    fp := E.env.font;
    IF (u < 20H) & (u >= 0) THEN
      c := I.Filter(u, ignored);
      IF c = u THEN RETURN u END
    END;
    IF (u >= 20H) & (u < 7FH) THEN RETURN u
    ELSIF (u >= 0) & (u < 80H) THEN I.IllSeq(u, FALSE, FALSE); RETURN 0
    ELSIF (Cp.defcf # 0) & (u <= 0FFFFH) THEN
      UniName(buf); I.CPushback(buf); RoffUnimap.AddUni(u);
      RETURN C.WordSp
    ELSE
      (* the C prints "%U" as it is, no printf conversion (PLAN.md,
         "Upstream bugs"); the code, as U+XXXX, is the user's choice #1b
         (PLAN.md, Phase 7.7, chunk 1), once for each code (#4a, Phase
         17.12) *)
      UniHex(hex);
      buf[0] := "U"; buf[1] := "+"; j := 0;
      REPEAT buf[j + 2] := hex[j]; INC(j) UNTIL hex[j - 1] = 0X;
      IF Msg.Warns(Msg.WarnChar) & Msg.Once(buf) THEN
        Msg.Begin; RoffDiag.String("no glyph available for U+");
        RoffDiag.String(hex); Msg.End
      END;
      IF Cp.tryglf # 0 THEN RETURN 0 END;
      RETURN Space
    END
  END
END Un2tr;

(* setuc0: the character for the Unicode code u, with the environment's
   chbits and its font; 0 if none *)
PROCEDURE SetUc0(u: INTEGER): Tchar;
VAR f: INTEGER; c: Tchar;
BEGIN
  c := Un2tr(u, f);
  IF (c # 0) & ~C.IsMot(c) THEN c := OnFont(c, f) END;
  RETURN c
END SetUc0;

(* The requests *)

(* .fallback F G ...: the fonts a character not on F is looked for on,
   before the special fonts *)
PROCEDURE CaseFallback;
VAR fb, t: F.Ints; i, j, k, n: INTEGER; p: F.Pos;
BEGIN
  IF I.Skip(TRUE) THEN RETURN END;
  i := I.Getrq({1});
  j := F.FindFt(i, TRUE);
  IF j < 0 THEN RETURN END;
  NEW(fb, 4); n := 0;
  REPEAT
    IF I.Skip(FALSE) THEN END;
    i := I.Getrq({1});
    IF n = LEN(fb^) THEN
      NEW(t, 2 * n);
      FOR k := 0 TO n - 1 DO t[k] := fb[k] END;
      fb := t
    END;
    fb[n] := i; INC(n)
  UNTIL i = 0;
  p := F.pos[j]; p.fallback := fb
END CaseFallback;

(* .hidechar F c ...: the characters c no longer on the font F, so they
   are looked for elsewhere *)
PROCEDURE CaseHidechar;
VAR savfont, savfont1, i, j: INTEGER; k: Tchar; p: F.Pos;
BEGIN
  savfont := E.env.font; savfont1 := E.env.font1;
  IF I.Skip(TRUE) THEN RETURN END;
  i := I.Getrq({1});
  j := F.FindFt(i, TRUE);
  IF j < 0 THEN RETURN END;
  E.env.font := j; E.env.font1 := j;
  W.Mchbits;
  p := F.pos[j];
  LOOP
    k := I.Getch(); i := C.Cbits(k);
    IF i = Nl THEN EXIT END;
    IF (C.Fbits(k) = j) & ~C.IsMot(k) & (i # Space) THEN
      IF (i >= FT.nchtab + 128 - 32) & (p.afmpos > 0) THEN
        DEC(i, FT.nchtab + 128)
      END;
      (* The C writes fitab[j][i - 32] for any i; one before the table
         (a control character, or an AFM font's code just below its own
         characters) is left alone (decision 11). *)
      IF (i >= 32) & (p.fitab # NIL) & (i - 32 < LEN(p.fitab^)) THEN
        p.fitab[i - 32] := 0
      END
    END
  END;
  E.env.font := savfont; E.env.font1 := savfont1;
  W.Mchbits;
  W.ZapWCache(FALSE)
END CaseHidechar;

PROCEDURE Init*;
BEGIN
  Es.setch := SetCh; Es.setabs := SetAbs; Es.special := Special;
  I.setuc0 := SetUc0;
  T.Set("fallback", CaseFallback); T.Set("hidechar", CaseHidechar)
END Init;

END TroffGlyphs.
