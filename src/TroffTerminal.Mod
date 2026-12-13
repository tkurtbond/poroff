MODULE TroffTerminal;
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
(*	from OpenSolaris "n6.c	1.12	05/06/08 SMI"	*)
(*	from OpenSolaris "n10.c	1.15	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)n6.c	1.51 (gritter) 6/19/11
 * Sccsid @(#)n10.c	1.33 (gritter) 12/25/06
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

(* TroffTerminal: nroff's device, a terminal or printer driven by a
   table (TroffTerm), where every character is a whole number of
   character cells wide, there is one size, and fonts are only names.
   From heirloom-doctools' troff/nroff.d/n6.c (width, setch, setabs,
   tr2un, findft, mchbits, setps, setht, setslant, caseft, setfont,
   setwd, casefp, casefps, casebd, casevs, setuc0, discard, setanchor,
   setlink, setulink, casedummy and the empty requests) and n10.c
   (ptinit's settings after the table is read, specnames), CDDL, as
   this module is. n6.c's mot, sethl, makem and xlss are
   TroffEscapes', which does them nroff's way under TroffNum.nroff.

   The output (n10.c's ptout and its kin) is not here yet: those
   methods halt (TroffDev, 106). *)

IMPORT RoffCtype, RoffDiag, C := TroffChars, I := TroffInput,
  Ma := TroffMacros, N := TroffNum, R := TroffRegs, E := TroffEnv,
  Es := TroffEscapes, T := TroffMain, Cond := TroffCond,
  Msg := TroffMsg, CT := TroffCharTab, FT := TroffFontTab,
  Dev := TroffDev, Term := TroffTerm, Names := TroffNames;

CONST
  Space = 32;
  Inch = 240;  (* INCH: basic units an inch, on every terminal *)
  NFont = 10;  (* NFONT: the font positions, 0 .. NFONT *)
  Spec = Term.SpecStart;  (* _SPECCHAR_ST: the table's first name *)

TYPE
  Tchar = C.Tchar;
  Terminal = POINTER TO RECORD (Dev.DeviceDesc) END;

VAR
  t-: Term.Table;  (* the terminal's table *)
  multi-: BOOLEAN;  (* multi_locale: a character past the table's
    names is a Unicode code, as wide as wcwidth says *)
  csiWidth: ARRAY 4 OF INTEGER;  (* csi_width: cells for wcwidth's
    0 .. 3 *)

(* Widths *)

(* width: j's width in basic units, a cell (t.char) for each of the
   table's characters; widthp is set to it *)
PROCEDURE Width(j: Tchar): INTEGER;
VAR i, k, n: INTEGER;
BEGIN
  IF C.IsAdjSpc(j) THEN RETURN 0 END;
  IF C.IsZbit(j) OR C.IsMot(j) THEN
    IF C.IsZbit(j) OR C.IsVMot(j) THEN RETURN 0 END;
    k := C.AbsMot(j);
    IF C.IsNMot(j) THEN k := -k END;
    RETURN k
  END;
  i := C.Cbits(j);
  IF C.IsXFunc(j, C.Char) THEN
    (* a .char's character: the width it was set at; widthp is left *)
    n := CT.Index(j);
    IF n < 0 THEN RETURN 0 END;
    RETURN CT.charout[n].width
  END;
  IF i < Space THEN
    IF i = 8 THEN RETURN -FT.widthp
    ELSIF i = C.Presc THEN i := Ma.eschar
    ELSIF C.IsControl(i) THEN RETURN 0
    END
  END;
  IF i = E.env.ohc THEN RETURN 0 END;
  IF multi & (i >= FT.nchtab + Spec) THEN
    i := RoffCtype.Width(i - FT.nchtab - Spec);
    IF (i < 0) OR (i >= LEN(csiWidth)) THEN i := 0 END;
    k := t.char * csiWidth[i]
  ELSE
    IF i < LEN(FT.trtab^) THEN i := FT.trtab[i] END;
    IF i < Space THEN RETURN 0 END;
    (* The C reads t.width past its end for a code past the table
       (NROFFCHARS); here such a character is 0 wide (decision 11). *)
    IF i < LEN(t.width^) THEN k := t.width[i] * t.char ELSE k := 0 END
  END;
  FT.widthp := k;
  RETURN k
END Width;

(* mchbits: chbits from the font alone, and the spaces a character
   space wide *)
PROCEDURE Mchbits;
BEGIN
  E.env.chbits := C.SetFbits(0, E.env.font);
  E.env.sps := Width(C.SetCbits(E.env.chbits, Space));
  E.env.ses := E.env.sps
END Mchbits;

(* Characters *)

(* chbits on the character c *)
PROCEDURE WithBits(c: INTEGER): Tchar;
BEGIN
  RETURN C.SetCbits(E.env.chbits, c)
END WithBits;

(* setuc0: the character of Unicode code n, \[uXXXX] and UTF-8 text:
   past the table's names if not ASCII. The C ors chbits into an int
   there, which drops its font (it is above bit 32), so that \fBé\fP
   isn't bold; here it has its font, as in groff: the user's choice #4b
   (PLAN.md, Phase 9.1, chunk 3). *)
PROCEDURE SetUc0(n: INTEGER): Tchar;
VAR k: INTEGER;
BEGIN
  IF (n < 0) OR (n >= 128) THEN
    k := n + FT.nchtab + Spec;
    (* The C grows the tables only to k, so that k itself is past
       them when k is NCHARS; here they hold k (decision 11). *)
    IF k >= FT.nchars THEN FT.MoreChars(k + 1) END;
    RETURN WithBits(k)
  END;
  RETURN WithBits(n)
END SetUc0;

PROCEDURE IsDigit(c: CHAR): BOOLEAN;
BEGIN
  RETURN (c >= "0") & (c <= "9")
END IsDigit;

PROCEDURE IsHex(c: CHAR): BOOLEAN;
BEGIN
  RETURN IsDigit(c) OR (c >= "a") & (c <= "f") OR (c >= "A") & (c <= "F")
END IsHex;

PROCEDURE Hex(c: CHAR): INTEGER;
BEGIN
  IF c <= "9" THEN RETURN ORD(c) - ORD("0") END;
  RETURN ORD(CAP(c)) - ORD("A") + 10
END Hex;

PROCEDURE Missing(delim: INTEGER; name-: ARRAY OF CHAR; bracket: BOOLEAN);
BEGIN
  IF Msg.Warns(Msg.WarnChar) THEN
    Msg.Begin; RoffDiag.String("missing glyph \");
    IF delim # 0 THEN RoffDiag.Char(CHR(delim)) END;
    RoffDiag.String(name);
    IF bracket THEN RoffDiag.Char("]") END;
    Msg.End
  END
END Missing;

(* setch: \(xx, \[name] (delim "[") and \C'name' (delim "C"): the
   table's character, or 0 for none. \C'x' and \[x] give the character
   x itself, and \C'xy' is \(xy. A name over 39 characters is cut
   there. getach gives nothing above 7FH, so the name's characters are
   as read. The user's choices (PLAN.md, Phase 9.1, chunk 3), as groff
   does: \[], which the C reads as \( is, taking the two characters
   after it, is a missing glyph and reads nothing (#1b); \[name with no
   ], which the C takes without a word when the name is one or two
   characters, warns of the missing delimiter (#2b); and \C'x', \[x]
   and \[charNNN], which the C gives with no font, have the font now
   (#4b). *)
PROCEDURE SetCh(delim: INTEGER): Tchar;
VAR temp: ARRAY 40 OF CHAR; s, j, l, n: INTEGER;
BEGIN
  s := 0;
  IF delim = ORD("C") THEN
    REPEAT
      j := I.Getach();
      IF s < LEN(temp) - 1 THEN temp[s] := CHR(j); INC(s) END
    UNTIL (j = 0) OR (s # 1) & (j = ORD(temp[0]));
    IF s = 3 THEN RETURN WithBits(ORD(temp[1]))
    ELSIF s = 4 THEN temp[0] := temp[1]; temp[1] := temp[2]; s := 2
    ELSE
      temp[s] := 0X;
      IF j # ORD(temp[0]) THEN I.NoDelim(ORD(temp[0]))
      ELSE Missing(ORD("C"), temp, FALSE)
      END;
      RETURN 0
    END
  ELSE
    j := 1;
    IF delim = ORD("[") THEN j := I.Getach() END;
    IF (delim = ORD("[")) & (j = ORD("]")) THEN
      Missing(ORD("["), "", TRUE); RETURN 0
    ELSIF delim = ORD("[") THEN
      temp[0] := CHR(j); s := 1;
      LOOP
        j := I.Getach();
        IF (j = ORD("]")) OR (j = 0) THEN EXIT END;
        IF s < LEN(temp) - 1 THEN temp[s] := CHR(j); INC(s) END
      END;
      IF j # ORD("]") THEN I.NoDelim(ORD("]")) END;
      IF s = 1 THEN RETURN WithBits(ORD(temp[0]))
      ELSIF s # 2 THEN
        temp[s] := 0X;
        IF j = ORD("]") THEN
          l := s;
          IF N.gemu THEN
            IF (l = 5) & (temp[0] = "u") & IsHex(temp[1]) & IsHex(temp[2])
                & IsHex(temp[3]) & IsHex(temp[4]) THEN
              n := ((Hex(temp[1]) * 16 + Hex(temp[2])) * 16 + Hex(temp[3]))
                * 16 + Hex(temp[4]);
              IF n # 0 THEN RETURN SetUc0(n) END
            ELSIF ((l = 6) OR (l = 7) & IsDigit(temp[6])) & IsDigit(temp[5])
                & IsDigit(temp[4]) & (temp[0] = "c") & (temp[1] = "h")
                & (temp[2] = "a") & (temp[3] = "r") THEN
              n := 0;
              FOR j := 4 TO l - 1 DO n := n * 10 + ORD(temp[j]) - ORD("0") END;
              IF n <= 255 THEN RETURN WithBits(n + FT.nchtab + Spec) END
            END
          END;
          j := Term.Find(t, temp);
          IF j > 0 THEN RETURN WithBits(j) END;
          Missing(ORD("["), temp, TRUE);
          RETURN 0
        END
      END
    ELSE
      j := I.Getach();
      IF j = 0 THEN RETURN 0 END;
      temp[0] := CHR(j);
      j := I.Getach();
      IF j = 0 THEN RETURN 0 END;
      temp[1] := CHR(j); s := 2
    END
  END;
  temp[s] := 0X;
  j := Term.Find(t, temp);
  IF j > 0 THEN RETURN WithBits(j) END;
  Missing(delim, temp, FALSE);
  RETURN 0
END SetCh;

(* setabs: \N'n', the character of code n past the table's names *)
PROCEDURE SetAbs(): Tchar;
VAR n: INTEGER; c: Tchar;
BEGIN
  c := I.Getch();
  n := N.Inumb(0);
  c := I.Getch();
  IF N.nonumb OR (n + FT.nchtab + Spec >= FT.nchars) THEN RETURN 0 END;
  (* The C checks only the top, so a negative n is the table's names
     from the end and then other characters (\N'-5' set # on -T37).
     An error and nothing set, as troff's (TroffGlyphs) and groff's:
     the user's choice #5b (PLAN.md, Phase 9.1, chunk 3). *)
  IF n < 0 THEN
    Msg.Begin; RoffDiag.String("negative character code in \N: ");
    RoffDiag.Int(n); Msg.End;
    RETURN 0
  END;
  RETURN n + FT.nchtab + Spec
END SetAbs;

(* specnames: the characters the formatter knows by name, from the
   table; __, the first that isn't a letter or digit for underlining,
   is NROFFCHARS if the table has none *)
PROCEDURE SpecNames;
BEGIN
  FT.cHyphen := Term.Find(t, "hy"); FT.cEmdash := Term.Find(t, "em");
  FT.cEndash := 0; FT.cRule := Term.Find(t, "ru");
  FT.cMinus := Term.Find(t, "\-"); FT.cFi := Term.Find(t, "fi");
  FT.cFl := Term.Find(t, "fl"); FT.cFf := Term.Find(t, "ff");
  FT.cFfi := Term.Find(t, "Fi"); FT.cFfl := Term.Find(t, "Fl");
  FT.cAcute := Term.Find(t, "aa"); FT.cGrave := Term.Find(t, "ga");
  FT.cUnder := Term.Find(t, "ul"); FT.cRooten := Term.Find(t, "rn");
  FT.cBoxrule := Term.Find(t, "br"); FT.cLefthand := Term.Find(t, "lh");
  FT.cDagger := 0;
  FT.cIsalnum := Term.Find(t, "__");
  IF FT.cIsalnum = 0 THEN FT.cIsalnum := FT.FirstNChars END;
  Ma.minus := FT.cMinus; Ma.acute := FT.cAcute; Ma.grave := FT.cGrave;
  Ma.under := FT.cUnder
END SpecNames;

(* tr2un: the Unicode code of character i: past the table's names,
   its code; ASCII, itself; a name, 0 *)
PROCEDURE Tr2un(i: INTEGER): INTEGER;
VAR k: INTEGER;
BEGIN
  k := C.Cbits(i);
  IF k >= FT.nchtab + Spec THEN RETURN k - FT.nchtab - Spec END;
  IF k >= 128 THEN RETURN 0 END;
  RETURN k
END Tr2un;

(* Fonts *)

(* findft: the position the font named i is at, or -1, with a warning
   if required; a digit below the special font's position is that
   position. Nothing is mounted. *)
PROCEDURE FindFt(i: INTEGER; required: BOOLEAN): INTEGER;
VAR k: INTEGER; name: Names.String;
BEGIN
  k := i - ORD("0");
  IF (k >= 0) & (k <= FT.nfonts) & (k < FT.smnt) THEN RETURN k END;
  k := 0;
  LOOP
    IF (k < LEN(FT.label^)) & (FT.label[k] = i) THEN RETURN k END;
    IF k > FT.nfonts THEN
      IF required & Msg.Warns(Msg.WarnFont) THEN
        name := Names.Name(i);
        Msg.Begin; RoffDiag.String(name^);
        RoffDiag.String(": no such font"); Msg.End
      END;
      RETURN -1
    END;
    INC(k)
  END
END FindFt;

(* setfont: .ft's (request) or \f's font made the font now; P or none
   is the font before *)
PROCEDURE SetFont(request: BOOLEAN);
VAR i, j: INTEGER;
BEGIN
  IF request THEN i := I.Getrq({0, 1}) ELSE i := I.Getsn(FALSE) END;
  IF (i = 0) OR (i = ORD("P")) THEN j := E.env.font1
  ELSIF i = ORD("0") THEN RETURN
  ELSE
    j := FindFt(i, FALSE);
    IF j = -1 THEN
      IF I.xflag # 0 THEN E.env.font1 := E.env.font END;
      RETURN
    END
  END;
  E.env.font1 := E.env.font; E.env.font := j;
  Mchbits
END SetFont;

PROCEDURE SetFont0;
BEGIN
  SetFont(FALSE)
END SetFont0;

PROCEDURE CaseFt;
BEGIN
  IF I.Skip(FALSE) THEN END;
  SetFont(TRUE)
END CaseFt;

(* .if F name *)
PROCEDURE FontExists(name: INTEGER): BOOLEAN;
BEGIN
  RETURN FindFt(name, FALSE) # -1
END FontExists;

(* .fp N name: the name given to position N, 0 .. nfonts; nothing is
   read *)
PROCEDURE CaseFp;
VAR i, j: INTEGER;
BEGIN
  IF I.Skip(TRUE) THEN END;
  i := C.Cbits(I.Getch()) - ORD("0");
  IF (i < 0) OR (i > FT.nfonts) THEN RETURN END;
  IF I.Skip(TRUE) THEN RETURN END;
  j := I.Getrq({0, 1});
  IF j = 0 THEN RETURN END;
  FT.label[i] := j
END CaseFp;

(* .fps: .fp's arguments after a name, which is read and dropped *)
PROCEDURE CaseFps;
VAR c: CHAR;
BEGIN
  IF I.Skip(TRUE) THEN END;
  c := I.Getname();
  CaseFp
END CaseFps;

(* .bd F N, .bd S F N: the font's emboldening, as troff's .bd, but
   with no width to forget *)
PROCEDURE CaseBd;
VAR i, j, k: INTEGER; found: BOOLEAN;
BEGIN
  j := 0; k := 0;
  LOOP
    found := FALSE;
    IF ~I.Skip(TRUE) THEN
      i := I.Getrq({});
      IF i # 0 THEN j := FindFt(i, TRUE); found := j # -1 END
    END;
    IF ~found THEN
      IF k = 0 THEN RETURN END;
      EXIT
    END;
    IF j # FT.smnt THEN
      IF k # 0 THEN FT.sbold := j; j := k END;
      EXIT
    END;
    k := FT.smnt
  END;
  (* .bd S with no font after: the C sets bdtab[-1], before the
     table; here nothing is set (decision 11) *)
  IF j >= 0 THEN
    IF I.Skip(FALSE) THEN END;
    INC(N.noscale);
    FT.bd[j] := N.Hatoi();
    N.noscale := 0
  END
END CaseBd;

(* Sizes *)

(* casevs: .vs, in points if no unit is given, at least a line *)
PROCEDURE CaseVs;
VAR i: INTEGER;
BEGIN
  IF I.Skip(FALSE) THEN END;
  INC(N.vflag);
  N.dfact := Inch; N.dfactd := 72; N.res := N.vert;
  i := N.Inumb(E.env.lss);
  IF N.nonumb THEN i := E.env.lss1 END;
  IF (I.xflag # 0) & (i < 0) THEN
    IF Msg.Warns(Msg.WarnRange) THEN
      Msg.Error("negative vertical spacing ignored")
    END;
    i := E.env.lss1
  END;
  IF i < N.vert THEN i := N.vert END;
  E.env.lss1 := E.env.lss;
  E.env.lss := i
END CaseVs;

PROCEDURE IsDigitCode(c: INTEGER): BOOLEAN;
BEGIN
  RETURN (c >= ORD("0")) & (c <= ORD("9"))
END IsDigitCode;

(* setps: \s, read as troff reads it, and the size left as it is *)
PROCEDURE SetPs;
VAR c: Tchar; i, j, k: INTEGER;
BEGIN
  INC(I.noschr);
  c := I.Getch(); i := C.Cbits(c);
  IF I.noschr # 0 THEN DEC(I.noschr) END;
  IF C.IsMot(c) & (I.xflag # 0) THEN RETURN END;
  IF IsDigitCode(i) THEN
    DEC(i, ORD("0"));
    IF (i # 0) & (i <= 3) THEN
      I.ch := I.Getch();
      IF IsDigitCode(C.Cbits(I.ch)) THEN I.ch := 0 END
    END
  ELSIF i = ORD("(") THEN
    c := I.Getch(); c := I.Getch()
  ELSIF (i = ORD("+")) OR (i = ORD("-")) THEN
    c := I.Getch(); j := C.Cbits(c);
    IF IsDigitCode(j) THEN
    ELSIF j = ORD("(") THEN
      c := I.Getch(); c := I.Getch()
    ELSIF I.xflag # 0 THEN
      IF j = ORD("[") THEN k := ORD("]") ELSE k := j END;
      c := C.SetCbits(c, k);
      j := N.Hatoi();
      IF N.nonumb THEN RETURN END;
      IF ~Es.IsSame(I.Getch(), c) THEN I.NoDelim(k) END
    END
  ELSIF I.xflag # 0 THEN
    IF i = ORD("[") THEN i := ORD("]"); c := C.SetCbits(c, i) END;
    j := N.Inumb(E.env.apts);
    IF N.nonumb THEN RETURN END;
    IF ~Es.IsSame(I.Getch(), c) THEN I.NoDelim(i) END
  END
END SetPs;

(* setht, setslant: \H'n' and \S'n', read and dropped *)
PROCEDURE SetHt(): Tchar;
VAR n: INTEGER; c: Tchar;
BEGIN
  c := I.Getch();
  n := N.Inumb(E.env.apts);
  c := I.Getch();
  RETURN 0
END SetHt;

PROCEDURE SetSlant(): Tchar;
VAR n: INTEGER; c: Tchar;
BEGIN
  c := I.Getch();
  n := N.Inumb(0);
  c := I.Getch();
  RETURN 0
END SetSlant;

(* \w *)

(* setwd: \w'...', the width of what is between the delimiters, read
   back as a number; ct, sb and st set from it. The C doesn't start sb
   at 0, so it keeps the last \w's when this one goes no lower; here
   it starts at 0, as troff's and groff's do: the user's choice #3b
   (PLAN.md, Phase 9.1, chunk 3). *)
PROCEDURE SetWd;
VAR base, wid, emsz, k: INTEGER;
  savhp, savapts, savapts1, savfont, savfont1, savpts, savpts1, savlgf: INTEGER;
  i, delim: Tchar; hp, sb, st, ct: R.Reg; num: R.Chars; measure: BOOLEAN;
BEGIN
  sb := R.Get(R.SB); st := R.Get(R.ST); ct := R.Get(R.CT);
  base := 0; sb.val := 0; st.val := 0; wid := 0; ct.val := 0;
  i := I.Getch();
  IF C.IsMot(i) THEN RETURN END;
  delim := i;
  hp := R.Get(R.HP); savhp := hp.val; hp.val := 0;
  savapts := E.env.apts; savapts1 := E.env.apts1;
  savfont := E.env.font; savfont1 := E.env.font1;
  savpts := E.env.pts; savpts1 := E.env.pts1;
  savlgf := I.lgf; I.lgf := 0;
  LOOP
    i := I.Getch();
    IF Es.IsSame(i, delim) OR I.nlflg THEN EXIT END;
    k := Width(i);
    INC(wid, k);
    hp := R.Get(R.HP); INC(hp.val, k);
    measure := TRUE;
    IF ~C.IsMot(i) THEN emsz := (Inch * E.env.pts + 36) DIV 72
    ELSIF C.IsVMot(i) THEN
      k := C.AbsMot(i);
      IF C.IsNMot(i) THEN k := -k END;
      DEC(base, k);
      emsz := 0
    ELSE measure := FALSE
    END;
    IF measure THEN
      sb := R.Get(R.SB); st := R.Get(R.ST);
      IF base < sb.val THEN sb.val := base END;
      k := base + emsz;
      IF k > st.val THEN st.val := k END
    END
  END;
  R.Clean(num); R.PutNumber(num, wid, 0, 0);
  IF ~Es.IsSame(i, delim) THEN
    I.NoDelim(SHORT(delim MOD 100H));
    (* the newline put back after the width, as troff's (PLAN.md,
       Phase 7.5, chunk 1, #1a) *)
    IF I.nlflg THEN R.Put(num, i); I.nlflg := FALSE END
  END;
  IF num.n > 0 THEN I.Pushback(num.c^, num.n) END;
  R.SetNr("rst", 0, 0); R.SetNr("rsb", 0, 0);
  hp := R.Get(R.HP); hp.val := savhp;
  E.env.apts := savapts; E.env.apts1 := savapts1;
  E.env.font := savfont; E.env.font1 := savfont1;
  E.env.pts := savpts; E.env.pts1 := savpts1;
  I.lgf := savlgf;
  Mchbits
END SetWd;

(* \A, \T and \W, which a terminal has no use for *)

(* discard: a delimited argument read and dropped; a line's end inside
   ends it unless it was a space getach turned to nothing *)
PROCEDURE Discard;
VAR c, delim: INTEGER;
BEGIN
  delim := I.Getach();
  IF delim # 0 THEN
    LOOP
      c := I.Getach();
      IF c = 0 THEN
        IF C.Cbits(I.ch) = Space THEN I.ch := 0 ELSE EXIT END
      END;
      IF c = delim THEN EXIT END
    END
  END
END Discard;

PROCEDURE SetAnchor(): Tchar;
BEGIN
  Discard; RETURN 0
END SetAnchor;

(* setlink, setulink: \T and \W alternate, an argument on the first
   of each pair *)
PROCEDURE SetLink(): Tchar;
BEGIN
  IF E.env.linkin = 0 THEN E.env.linkin := 1 ELSE E.env.linkin := 0 END;
  IF E.env.linkin # 0 THEN Discard END;
  RETURN 0
END SetLink;

(* getch's backspace: a cell back *)
PROCEDURE Backspace(): Tchar;
BEGIN
  RETURN Es.Makem(-Width(C.SetCbits(E.env.chbits, Space)))
END Backspace;

(* N.em: an em is a cell *)
PROCEDURE Em(): INTEGER;
BEGIN
  RETURN t.em
END Em;

(* The requests nroff has but does nothing with: casedummy and the
   empty ones *)
PROCEDURE Dummy;
END Dummy;

(* The registers *)

PROCEDURE RegS(VAR v: R.Value);
BEGIN v.i := E.env.pts
END RegS;

PROCEDURE RegSr(VAR v: R.Value);
BEGIN v.i := E.env.apts
END RegSr;

PROCEDURE RegPs(VAR v: R.Value);
BEGIN v.i := E.env.pts * 3
END RegPs;

PROCEDURE RegPsr(VAR v: R.Value);
BEGIN v.i := E.env.apts * 3
END RegPsr;

PROCEDURE RegF(VAR v: R.Value);
BEGIN v.i := E.env.font
END RegF;

PROCEDURE RegW(VAR v: R.Value);
BEGIN v.i := FT.widthp
END RegW;

PROCEDURE RegB(VAR v: R.Value);
BEGIN v.i := FT.bd[E.env.font]
END RegB;

PROCEDURE RegZero(VAR v: R.Value);
BEGIN v.i := 0
END RegZero;

PROCEDURE RegSs(VAR v: R.Value);
BEGIN v.i := E.env.spacesz
END RegSs;

PROCEDURE RegSss(VAR v: R.Value);
BEGIN v.i := E.env.sesspsz
END RegSss;

PROCEDURE RegMinss(VAR v: R.Value);
BEGIN
  IF E.env.minspsz # 0 THEN v.i := E.env.minspsz ELSE v.i := E.env.spacesz END
END RegMinss;

PROCEDURE RegLetss(VAR v: R.Value);
BEGIN v.i := E.env.letspsz
END RegLetss;

(* The device's methods *)

PROCEDURE (d: Terminal) Width*(c: Tchar): INTEGER;
BEGIN RETURN Width(c)
END Width;

PROCEDURE (d: Terminal) KernAdjust*(c, e: Tchar): INTEGER;
BEGIN RETURN 0
END KernAdjust;

PROCEDURE (d: Terminal) Mchbits*;
BEGIN Mchbits
END Mchbits;

PROCEDURE (d: Terminal) FindFt*(i: INTEGER; required: BOOLEAN): INTEGER;
BEGIN RETURN FindFt(i, required)
END FindFt;

PROCEDURE (d: Terminal) Tr2un*(i, f: INTEGER): INTEGER;
BEGIN RETURN Tr2un(i)
END Tr2un;

PROCEDURE (d: Terminal) CharCode*(name-: ARRAY OF CHAR): INTEGER;
  VAR k: INTEGER;
BEGIN
  k := Term.Find(t, name);
  IF k = 0 THEN k := Term.Add(t, name) END;
  RETURN k
END CharCode;

(* Starting *)

PROCEDURE SetDummies;
CONST
  List = "track fallback hidechar fzoom kern papersize mediasize lhang rhang kernpair kernbefore kernafter ftr feature trimat bleedat cropat fspacewidth spacewidth fdeferlig fkern minss letadj adjletpen adjpenalty elpchar elppen exhyp lastlinestretch letcalc letpen letshp letspc letstren letthresh linepenalty looseness overrunpenalty rhanglevel wrdspc wscalc wsmark wsmin wswarn ps lg flig cs ss ";
VAR name: ARRAY 24 OF CHAR; s: ARRAY LEN(List) + 1 OF CHAR; i, j: INTEGER;
BEGIN
  s := List; i := 0; j := 0;
  WHILE s[i] # 0X DO
    IF s[i] = " " THEN name[j] := 0X; T.Set(name, Dummy); j := 0
    ELSE name[j] := s[i]; INC(j)
    END;
    INC(i)
  END
END SetDummies;

(* ptinit: the table for -T name read from prefix + name (prefix the
   C's termtab), and the formatter set up for it: its units, fonts R,
   I, B, BI and S at 1 to 5, its characters, the environment's spaces,
   tabs and lengths, and this module's requests, escapes and registers
   hooked in. utf8Locale is the C's test that the locale is UTF-8,
   which -Tlocale reads tab.utf8 for; multi its multi_locale; eqflg
   -e's, which moves by the terminal's finest steps. Gives 0, or the
   status Term.Read gives, its message written. *)
PROCEDURE Init*(prefix-, name-: ARRAY OF CHAR;
    utf8Locale, multiLocale, eqflg: BOOLEAN): INTEGER;
VAR d: Terminal; status, i, dtab: INTEGER;
BEGIN
  status := Term.Read(prefix, name, utf8Locale, t);
  IF status # 0 THEN RETURN status END;
  multi := multiLocale;
  csiWidth[0] := 1; csiWidth[1] := 1; csiWidth[2] := 2; csiWidth[3] := 3;
  IF t.utf8 THEN csiWidth[0] := 0 END;
  NEW(d); d.terminal := TRUE; Dev.dev := d;
  N.nroff := TRUE; N.inch := Inch;
  IF eqflg THEN N.hor := t.hor ELSE N.hor := t.adj END;
  N.vert := t.vert; N.em := Em;
  Es.halfline := t.halfline;
  FT.Init(NFont);
  FT.label[1] := ORD("R"); FT.label[2] := ORD("I"); FT.label[3] := ORD("B");
  FT.label[4] := C.Pair(ORD("B"), ORD("I")); FT.label[5] := ORD("S");
  FT.bd[3] := 3; FT.bd[4] := 3;
  FT.nfonts := 5; FT.smnt := 5;
  FT.nchtab := t.count;
  SpecNames;
  E.env.sps := t.em; E.env.ses := t.em; E.env.ics := 2 * t.em;
  dtab := 8 * t.em;
  FOR i := 0 TO 15 DO E.env.tabtab[i] := dtab * (i + 1) END;
  E.env.spacesz := Inch DIV 10; E.env.sesspsz := E.env.spacesz;
  E.env.lss := 12 * Inch DIV 72; E.env.lss1 := E.env.lss;
  E.env.ll := 65 * Inch DIV 10; E.env.ll1 := E.env.ll;
  E.env.lt := E.env.ll; E.env.lt1 := E.env.ll;
  Es.setps := SetPs; Es.setfont := SetFont0; Es.setwd := SetWd;
  Es.setht := SetHt; Es.setslant := SetSlant; Es.width := Width;
  Es.mchbits := Mchbits; Es.setch := SetCh; Es.setabs := SetAbs;
  Es.setanchor := SetAnchor; Es.setlink := SetLink;
  Es.setulink := SetLink;
  I.backspace := Backspace; I.setuc0 := SetUc0;
  Cond.fontExists := FontExists;
  SetDummies;
  T.Set("ft", CaseFt); T.Set("fp", CaseFp); T.Set("fps", CaseFps);
  T.Set("bd", CaseBd); T.Set("vs", CaseVs);
  R.Enter(".s", RegS); R.Enter(".sr", RegSr); R.Enter(".ps", RegPs);
  R.Enter(".psr", RegPsr); R.Enter(".f", RegF); R.Enter(".w", RegW);
  R.Enter(".b", RegB); R.Enter(".ascender", RegZero);
  R.Enter(".descender", RegZero); R.Enter(".fp", RegZero);
  R.Enter(".fzoom", RegZero); R.Enter(".ss", RegSs);
  R.Enter(".sss", RegSss); R.Enter(".minss", RegMinss);
  R.Enter(".letss", RegLetss);
  Mchbits;
  RETURN 0
END Init;

BEGIN
  t := NIL; multi := FALSE;
  csiWidth[0] := 1; csiWidth[1] := 1; csiWidth[2] := 2; csiWidth[3] := 3
END TroffTerminal.
